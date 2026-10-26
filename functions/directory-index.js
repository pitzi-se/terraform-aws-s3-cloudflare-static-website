// Viewer-request CloudFront Function (cloudfront-js-2.0).
// S3 REST origins behind OAC only apply the default root object to "/", so
// map folder URLs to their index document here:
// - "/path/" is rewritten internally to "/path/index.html".
// - "/path" (last segment has no ".") gets a 301 to "/path/" so relative
//   links in the served page resolve against the folder.
function querystringToString(querystring) {
  var parts = [];
  for (var key in querystring) {
    var entry = querystring[key];
    if (entry.multiValue) {
      for (var i = 0; i < entry.multiValue.length; i++) {
        parts.push(key + "=" + entry.multiValue[i].value);
      }
    } else {
      parts.push(key + "=" + entry.value);
    }
  }
  return parts.length ? "?" + parts.join("&") : "";
}

function handler(event) {
  var request = event.request;
  var uri = request.uri;

  if (uri === "/") {
    return request;
  }

  if (uri.charAt(uri.length - 1) === "/") {
    request.uri = uri + "index.html";
    return request;
  }

  if (uri.substring(uri.lastIndexOf("/") + 1).indexOf(".") === -1) {
    return {
      statusCode: 301,
      statusDescription: "Moved Permanently",
      headers: {
        location: { value: uri + "/" + querystringToString(request.querystring || {}) },
      },
    };
  }

  return request;
}
