variable "bucket_name" {
  description = "This corresponds to a unique bucket name in which you want to store your site contents. It is normally convention to use the domain name as the bucket name (eg. example.com)."
  type        = string
}
variable "tags" {
  description = "Tags you would like to apply across AWS resources."
  type        = map(string)
  default     = {}
}
variable "index_document" {
  description = "This corresponds to the default index document. (Defaults to index.html)"
  type        = string
  default     = "index.html"
}
variable "error_document" {
  description = "This corresponds to the default error document. (Defaults to error.html)"
  type        = string
  default     = "error.html"
}
variable "domain_name" {
  description = "This is the domain name you want to use to point your website. (eg. example.com, www.example.com etc)"
  type        = string
}
variable "cloudflare_zone_id" {
  description = "The DNS zone ID in which add the record. You can get this from the domain view in the cloudflare dashboard."
  type        = string
}
variable "region" {
  description = "The AWS region to create the S3 bucket in."
  type        = string
}
variable "subdomains" {
  type        = list(string)
  default     = null
  description = "A list of subdomains to point to the same S3 website."
}
variable "bucket_owners" {
  type        = list(string)
  description = "The ARNs of the principals that should be bucket owners."
}
variable "directory_index_rewrite" {
  type        = bool
  default     = true
  description = "Serve folder URLs with a viewer-request CloudFront Function: /path/ is rewritten to /path/index.html and extensionless /path is redirected (301) to /path/"
}
