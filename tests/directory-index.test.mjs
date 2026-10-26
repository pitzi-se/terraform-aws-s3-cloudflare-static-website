import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const src = readFileSync(new URL("../functions/directory-index.js", import.meta.url), "utf8");
const handler = new Function(`${src}; return handler;`)();
const run = (uri) => handler({ request: { uri, headers: {} } }).uri;

test("rewrites folder and extensionless URIs, leaves files and root alone", () => {
  assert.equal(run("/"), "/");
  assert.equal(run("/lab/"), "/lab/index.html");
  assert.equal(run("/lab/web-animations/"), "/lab/web-animations/index.html");
  assert.equal(run("/lab/web-animations"), "/lab/web-animations/index.html");
  assert.equal(run("/style.css"), "/style.css");
  assert.equal(run("/media/og-image.jpg"), "/media/og-image.jpg");
  assert.equal(run("/lab/web-animations/llms.txt"), "/lab/web-animations/llms.txt");
});
