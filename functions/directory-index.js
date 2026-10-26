// Viewer-request CloudFront Function (cloudfront-js-2.0).
// S3 REST origins behind OAC only apply the default root object to "/", so
// map folder URLs to their index document here.
function handler(event) {
  var request = event.request;
  var uri = request.uri;

  if (uri === "/") {
    return request;
  }

  if (uri.charAt(uri.length - 1) === "/") {
    request.uri = uri + "index.html";
  } else if (uri.substring(uri.lastIndexOf("/") + 1).indexOf(".") === -1) {
    request.uri = uri + "/index.html";
  }

  return request;
}
