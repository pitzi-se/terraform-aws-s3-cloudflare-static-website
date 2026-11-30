import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const src = readFileSync(new URL("../functions/directory-index.js", import.meta.url), "utf8");
const handler = new Function(`${src}; return handler;`)();
const run = (uri, querystring = {}) => handler({ request: { uri, querystring, headers: {} } });

test("rewrites trailing-slash URIs to index.html, leaves files and root alone", () => {
  assert.equal(run("/").uri, "/");
  assert.equal(run("/docs/").uri, "/docs/index.html");
  assert.equal(run("/docs/guide/").uri, "/docs/guide/index.html");
  assert.equal(run("/v1.2/docs/").uri, "/v1.2/docs/index.html");
  assert.equal(run("/style.css").uri, "/style.css");
  assert.equal(run("/media/og-image.jpg").uri, "/media/og-image.jpg");
  assert.equal(run("/docs/guide/llms.txt").uri, "/docs/guide/llms.txt");
  assert.equal(run("/assets/v1.2/app.min.js").uri, "/assets/v1.2/app.min.js");
});

test("redirects extensionless URIs to the trailing-slash form with a 301", () => {
  const res = run("/docs/guide");
  assert.equal(res.statusCode, 301);
  assert.equal(res.statusDescription, "Moved Permanently");
  assert.deepEqual(res.headers, { location: { value: "/docs/guide/" } });
});

test("only the last path segment decides whether a dot means a file", () => {
  const res = run("/v1.2/docs");
  assert.equal(res.statusCode, 301);
  assert.equal(res.headers.location.value, "/v1.2/docs/");
});

test("redirect preserves the query string including repeated keys", () => {
  const res = run("/docs/guide", {
    a: { value: "1" },
    b: { value: "2", multiValue: [{ value: "2" }, { value: "3" }] },
  });
  assert.equal(res.statusCode, 301);
  assert.equal(res.headers.location.value, "/docs/guide/?a=1&b=2&b=3");
});

test("redirect works when querystring is missing", () => {
  const res = handler({ request: { uri: "/docs", headers: {} } });
  assert.equal(res.headers.location.value, "/docs/");
});

test("returns the same request with other fields preserved when rewriting", () => {
  const request = { method: "GET", uri: "/docs/", querystring: {}, headers: { host: { value: "example.com" } } };
  const result = handler({ request });
  assert.equal(result, request);
  assert.equal(result.method, "GET");
  assert.deepEqual(result.headers, { host: { value: "example.com" } });
  assert.equal(result.uri, "/docs/index.html");
});
