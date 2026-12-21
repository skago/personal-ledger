#!/usr/bin/env node
"use strict";

/*
 * P4.1.1 prototype DOM regression.
 *
 * This is a browser test (not a model fixture test): it catches the P4.0.1
 * unconvertedOnly duplicate block / duplicate id and stale threshold copy.
 * It is intentionally optional because playwright-core is not a repository
 * dependency. From the repository root:
 *
 *   NODE_PATH=/path/to/node_modules node \
 *     docs/prototypes/p4-financial-review/checks/dom-regression.cjs
 *
 * Set CHROME_PATH when Chrome is not at the default macOS location.
 */

const assert = require("node:assert/strict");
const path = require("node:path");
const { pathToFileURL } = require("node:url");

let chromium;
try {
  ({ chromium } = require("playwright-core"));
} catch (error) {
  console.error("SKIP: playwright-core is not installed. Set NODE_PATH to a folder containing it.");
  process.exit(2);
}

const profile = path.resolve(__dirname, "..");
const BASE = pathToFileURL(path.join(profile, "index.html")).href;

(async function main() {
  const browser = await chromium.launch({
    headless: true,
    executablePath: process.env.CHROME_PATH || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    args: ["--allow-file-access-from-files"]
  });
  let passed = 0;
  const check = (name, condition, detail) => {
    assert.ok(condition, name + (detail ? " :: " + detail : ""));
    passed += 1;
  };

  try {
    const page = await browser.newPage({ viewport: { width: 1440, height: 1100 } });
    const runtimeErrors = [];
    page.on("pageerror", (error) => runtimeErrors.push(String(error.message)));

    const go = async (query) => {
      await page.goto(BASE + (query ? "?" + query : ""));
      await page.waitForFunction(() => !!window.P4_APP);
      await page.waitForTimeout(80);
    };

    const duplicateIds = async () => page.evaluate(() => {
      const ids = Array.from(document.querySelectorAll("[id]")).map((el) => el.id);
      return ids.filter((id, index) => ids.indexOf(id) !== index);
    });

    await go("scenario=unconvertedOnly");
    check("unconvertedOnly renders exactly one unconverted block",
          await page.locator(".unconverted-block").count() === 1);
    check("unconvertedOnly has exactly one unconverted title id",
          await page.locator("#unconvertedTitle").count() === 1);
    check("unconvertedOnly has no duplicate DOM ids",
          (await duplicateIds()).length === 0, JSON.stringify(await duplicateIds()));

    await go("scenario=unconverted");
    check("partial unconverted still renders its one excluded bucket block",
          await page.locator(".unconverted-block").count() === 1);

    await go("");
    check("the default report has no stale threshold tag", !(await page.locator("body").innerText()).includes("M15"));
    await page.locator('[data-action="toggle-evidence"][data-evidence="main"]').click();
    const evidence = await page.locator("#main-evidence").innerText();
    check("main evidence explains exact comparison without a threshold rule",
          evidence.includes("不设最低金额") && !evidence.includes("报告门槛"));
    check("main evidence has no technical rule tag", !evidence.includes("M15–M17"));

    for (const lang of ["zh-Hans", "zh-Hant", "en"]) {
      await go("scenario=unconvertedOnly&lang=" + lang);
      check(lang + " unconvertedOnly keeps one block and one title",
            await page.locator(".unconverted-block").count() === 1 &&
            await page.locator("#unconvertedTitle").count() === 1);
      check(lang + " unconvertedOnly has no duplicate ids",
            (await duplicateIds()).length === 0);
      const body = await page.locator("body").innerText();
      check(lang + " contains no old threshold wording",
            !body.includes("报告门槛") && !body.includes("報告門檻") &&
            !body.toLowerCase().includes("report threshold") &&
            !body.includes("M15–M17"));
    }

    assert.deepEqual(runtimeErrors, []);
    console.log("DOM CHECKS passed assertions: " + passed);
  } finally {
    await browser.close();
  }
})().catch((error) => {
  console.error(error && error.stack ? error.stack : error);
  process.exit(1);
});
