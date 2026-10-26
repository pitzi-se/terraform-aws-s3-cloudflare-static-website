import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const src = readFileSync(new URL("../functions/directory-index.js", import.meta.url), "utf8");
const handler = new Function(`${src}; return handler;`)();
const run = (uri) => handler({ request: { uri, headers: {} } }).uri;

test("rewrites folder and extensionless URIs, leaves files and root alone", () => {
  assert.equal(run("/"), "/");
  assert.equal(run("/docs/"), "/docs/index.html");
  assert.equal(run("/docs/guide/"), "/docs/guide/index.html");
  assert.equal(run("/docs/guide"), "/docs/guide/index.html");
  assert.equal(run("/style.css"), "/style.css");
  assert.equal(run("/media/og-image.jpg"), "/media/og-image.jpg");
  assert.equal(run("/docs/guide/llms.txt"), "/docs/guide/llms.txt");
});

test("only the last path segment decides whether a dot means a file", () => {
  assert.equal(run("/v1.2/docs"), "/v1.2/docs/index.html");
  assert.equal(run("/v1.2/docs/"), "/v1.2/docs/index.html");
  assert.equal(run("/assets/v1.2/app.min.js"), "/assets/v1.2/app.min.js");
});

test("returns the same request with other fields preserved", () => {
  const request = { method: "GET", uri: "/docs", headers: { host: { value: "example.com" } } };
  const result = handler({ request });
  assert.equal(result, request);
  assert.equal(result.method, "GET");
  assert.deepEqual(result.headers, { host: { value: "example.com" } });
  assert.equal(result.uri, "/docs/index.html");
});
