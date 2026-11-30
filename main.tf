/* ======= Steps ======= */

/* 1. Create bucket for storing static website files */
resource "aws_s3_bucket" "bucket" {
  bucket        = var.bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "access_block" {
  bucket = aws_s3_bucket.bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "acl_ownership" {
  depends_on = [aws_s3_bucket_public_access_block.access_block]
  bucket     = aws_s3_bucket.bucket.id
  rule {
    object_ownership = "BucketOwnerPreferred"
  }
}

resource "aws_s3_bucket_acl" "acl" {
  depends_on = [
    aws_s3_bucket_public_access_block.access_block,
    aws_s3_bucket_ownership_controls.acl_ownership
  ]
  bucket = aws_s3_bucket.bucket.id
  acl    = "private"
}

resource "aws_s3_bucket_policy" "permissions" {
  depends_on = [aws_s3_bucket_public_access_block.access_block]
  bucket     = aws_s3_bucket.bucket.id
  policy     = data.aws_iam_policy_document.permissions.json
}

data "aws_iam_policy_document" "permissions" {
  version = "2012-10-17"
  statement {
    sid    = "AllowCloudFrontServicePrincipal"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::${var.bucket_name}/*"]
    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.dist.arn]
    }
  }
  statement {
    sid    = "OwnerManageBucket"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = toset(var.bucket_owners)
    }
    actions = ["s3:*"]
    resources = [
      "arn:aws:s3:::${var.bucket_name}",
      "arn:aws:s3:::${var.bucket_name}/*"
    ]
  }
}

resource "aws_s3_bucket_website_configuration" "bucket_website" {
  depends_on = [aws_s3_bucket_public_access_block.access_block]
  bucket     = aws_s3_bucket.bucket.id
  index_document {
    suffix = "index.html"
  }
  error_document {
    key = "error.html"
  }
}

/* 2. Provision ACM certificate to verify domains */
provider "aws" {
  alias  = "useast1"
  region = "us-east-1"
}

resource "aws_acm_certificate" "cert" {
  provider          = aws.useast1
  domain_name       = var.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = var.tags
}

locals {
  aws_acm_cert_validation = tolist(aws_acm_certificate.cert.domain_validation_options)
}

/* 3. Provision ACM validation record via cloudflare */
resource "cloudflare_dns_record" "acm" {
  depends_on = [aws_acm_certificate.cert]

  zone_id = var.cloudflare_zone_id

  # ACM returns fully-qualified names with a trailing dot
  # ("_abc.example.com."); Cloudflare stores and returns them without one.
  # Passing AWS's value through verbatim therefore produces an in-place
  # update on every single plan that apply can never settle: apply writes
  # the dot, Cloudflare strips it, the next refresh sees a difference again.
  # A trailing dot is semantically redundant here anyway, since the name is
  # already absolute.
  name    = trimsuffix(local.aws_acm_cert_validation.0.resource_record_name, ".")
  content = trimsuffix(local.aws_acm_cert_validation.0.resource_record_value, ".")
  type    = local.aws_acm_cert_validation.0.resource_record_type
  ttl     = 1 # Automatic TTL management by Cloudflare
}

/* 3. ACM Validation after adding DNS record */
resource "aws_acm_certificate_validation" "cert" {
  depends_on      = [aws_acm_certificate.cert, cloudflare_dns_record.acm]
  provider        = aws.useast1
  certificate_arn = aws_acm_certificate.cert.arn
}

/* 4. Create CloudFront Origin Access Control for secure S3 access */
resource "aws_cloudfront_origin_access_control" "oac" {
  name                              = "${var.bucket_name}-oac"
  description                       = "OAC for ${var.bucket_name}"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

/* 4b. Viewer-request function mapping folder URLs to their index document */
resource "aws_cloudfront_function" "directory_index" {
  # CloudFront function names allow [A-Za-z0-9_-] and at most 64 chars (48 + 16).
  count   = var.directory_index_rewrite ? 1 : 0
  name    = "${substr(replace(var.bucket_name, "/[^a-zA-Z0-9_-]/", "-"), 0, 48)}-directory-index"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = file("${path.module}/functions/directory-index.js")
}

/* 5. Provision cloudfront distribution infront of S3 bucket */
resource "aws_cloudfront_distribution" "dist" {
  depends_on = [aws_s3_bucket.bucket, aws_acm_certificate_validation.cert, aws_s3_bucket_website_configuration.bucket_website, aws_s3_bucket_acl.acl]

  origin {
    domain_name              = aws_s3_bucket.bucket.bucket_regional_domain_name
    origin_id                = "S3-${var.bucket_name}"
    origin_access_control_id = aws_cloudfront_origin_access_control.oac.id
  }

  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = var.index_document

  aliases = [var.domain_name]

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "S3-${var.bucket_name}"

    forwarded_values {
      query_string = false

      cookies {
        forward = "none"
      }
    }

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 3600
    max_ttl                = 86400

    dynamic "function_association" {
      for_each = aws_cloudfront_function.directory_index
      content {
        event_type   = "viewer-request"
        function_arn = function_association.value.arn
      }
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.cert.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  custom_error_response {
    error_code         = 403
    response_code      = 404
    response_page_path = "/${var.error_document}"
  }

  custom_error_response {
    error_code         = 404
    response_code      = 404
    response_page_path = "/${var.error_document}"
  }

  tags = var.tags
}

/* 6. Add CNAME record to Cloudflare DNS which points to the newly created cloudfront distribution */
resource "cloudflare_dns_record" "cname" {
  depends_on = [aws_cloudfront_distribution.dist]

  zone_id = var.cloudflare_zone_id
  name    = var.domain_name
  content = aws_cloudfront_distribution.dist.domain_name
  type    = "CNAME"
  ttl     = 1 # Automatic TTL management by Cloudflare
}

resource "cloudflare_dns_record" "subdomains" {
  depends_on = [aws_cloudfront_distribution.dist]
  for_each   = toset(var.subdomains)

  zone_id = var.cloudflare_zone_id
  name    = each.value
  content = var.domain_name
  type    = "CNAME"
  ttl     = 1 # Automatic TTL management by Cloudflare
  proxied = true
}
