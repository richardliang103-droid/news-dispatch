import { chromium } from "playwright";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

// Serve only the local app and synthetic data. No requests reach production.
const browser = await chromium.launch();
try {
  const context = await browser.newContext();
  context.setDefaultTimeout(10000);
  const origin = "http://localhost:8080";
  let releaseFuse;
  const gate = new Promise(resolve => { releaseFuse = resolve; });
  const articles = [1, 2].map(id => ({
    id, ticker: "Test" + id, title: "News" + id,
    published: new Date(Date.UTC(2026, 1, id)).toISOString(), url: "#"
  }));
  await context.route("**/*", async route => {
    const url = new URL(route.request().url());
    if (url.pathname.endsWith("/supabase.min.js")) {
      return route.fulfill({contentType:"application/javascript", body: `
        window.supabase = { createClient: () => ({
          from(table) {
            return {
              data: table === "news" ? ${JSON.stringify(articles)} : [],
              select(){return this}, order(){return this}, eq(){return this},
              gte(){return this}, limit(){return this}
            };
          }
        }) };`});
    }
    if (url.pathname.endsWith("/fuse.min.mjs")) {
      await gate;
      return route.fulfill({headers:{"Access-Control-Allow-Origin":"*"},
        contentType:"application/javascript",
        body:"export default class { search(){ return [{item:{id:2}}] } }"});
    }
    if (url.origin !== origin || !["/index.html","/js/ui.js","/js/db.js","/js/clustering.js"].includes(url.pathname))
      return route.abort();
    return route.fulfill({
      contentType: url.pathname.endsWith(".js") ? "application/javascript" : "text/html; charset=utf-8",
      body: await readFile("." + url.pathname)
    });
  });
  const a = await context.newPage();
  const b = await context.newPage();
  for (const page of [a,b]) {
    page.on("pageerror", console.error);
    await page.goto(origin + "/index.html", {waitUntil:"domcontentloaded"});
    await page.locator('[data-star="1"]').waitFor();
  }
  await a.locator('[data-star="1"]').click();
  await b.locator('.starred[data-id="1"]').waitFor();
  await b.locator('[data-star="2"]').click();
  await a.locator('.starred[data-id="2"]').waitFor();
  assert.equal(await a.locator(".row.starred").count(), 2);
  await a.fill("#search", "News1");
  await a.click("#markAll");
  await b.locator('.row[data-id="1"]:not(.unread)').waitFor();
  assert.equal(await b.locator('.unread[data-id="2"]').count(), 1);
  await a.fill("#search", "unmatched");
  assert.equal(await a.locator(".row").count(), 0);
  releaseFuse();
  await a.locator('.row[data-id="2"]').waitFor();
} finally {
  await browser.close();
}
