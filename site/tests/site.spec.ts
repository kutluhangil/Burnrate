import { expect, test } from "@playwright/test"

test("TR root page renders SplitGapHero, live tour and zero console errors", async ({ page }) => {
  const errors: string[] = []
  page.on("pageerror", (err) => errors.push(err.message))
  page.on("console", (msg) => {
    if (msg.type() === "error") errors.push(msg.text())
  })

  await page.goto("/")
  await expect(page.locator("h1")).toContainText("Tokenlarını gör.")
  await expect(page.locator("h1")).toContainText("Maliyeti bil.")
  await expect(page.locator("#tour-title")).toContainText("Uygulamayı")

  // Switch OS in live tour
  const winBtn = page.locator('#tour [role="radio"]', { hasText: "Windows" })
  await winBtn.click()
  await expect(winBtn).toHaveAttribute("aria-checked", "true")
  await expect(page.locator("#tour [data-os='windows']")).toBeVisible()

  // Verify live tour iframe rendered panel content
  const frame = page.frameLocator("#tour iframe")
  await expect(frame.locator("#cost")).toBeVisible()

  // Verify EN link works
  await page.locator('a[href="/en/"]').first().click()
  await expect(page).toHaveURL(/\/en\/?$/)
  await expect(page.locator("h1")).toContainText("Every token.")
  await expect(page.locator("#tour-title")).toContainText("Take the")

  expect(errors).toEqual([])
})

test("Mobile viewport has no horizontal overflow", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto("/")
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1)
  expect(overflow).toBe(false)
})

test("Tokenjutsu privacy and support pages carry both languages", async ({ page }) => {
  for (const path of ["/tokenjutsu/privacy.html", "/tokenjutsu/support.html"]) {
    await page.goto(path)
    await expect(page.locator("h1")).toHaveCount(2)
    await expect(page.locator("#tr")).toContainText("destek@kutluhangil.dev")
  }
})
