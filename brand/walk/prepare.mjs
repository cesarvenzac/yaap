// Before the demo is filmed: the three requests have arrived, and the status line under the
// panel is blank, without the site's "Try it" hint. It then narrates each answer.
export default async ({ page }) => {
  await page.waitForFunction(() => document.querySelector("#mb-count")?.textContent === "3");
  await page.waitForTimeout(600); // the panel's entrance has finished
  await page.evaluate(() => { document.querySelector("#status").textContent = ""; });
};
