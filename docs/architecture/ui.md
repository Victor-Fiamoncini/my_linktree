# Layout and theme

The pixel-art Catppuccin frame: borders, fonts, theme cookie, mobile breakpoints.

- **Layout and theme**: a subtle pixel-art (RPG) take on the Catppuccin palette. Pixel lives only in
  the frame: `font-pixel` (Pixelify Sans) for headings, labels and buttons, while running text stays in
  `font-sans` (Atkinson Hyperlegible Next). Borders are the `px-*` utilities in
  `app/assets/tailwind/application.css` — a box-shadow in four directions draws a border with notched
  corners, plus a stepped drop shadow — tuned per element via `--px-line`/`--px-ink`/`--px-drop`/
  `--px-step`, except `px-panel` (a **Window**) and `px-dialog` (a **Dialog box**), whose finishes are fixed. Shadows take no layout space, so framed elements need ~8px of room (`m-1`/`p-1` on
  the parent) or `overflow` clips them. Nothing rotates, motion moves in `steps()`, and the blink
  cursor stops under `prefers-reduced-motion`. Sprites are `svg_icon` entries drawn on a tiny grid
  with `shape-rendering="crispEdges"`. The theme is server-rendered
  from a `theme` cookie (`ThemeHelper::DEFAULT_THEME` is `frappe`, the dark one, and the OS setting
  is deliberately ignored), so the first paint is already themed. The favicon follows it too: `public/icon-frappe.svg` and `icon-latte.svg` are the header's VF badge drawn on a 16px grid, and `theme_controller.js` swaps the `<link>` on toggle. `favicon.ico`, the touch and manifest icons are Frappé only (static files can't follow the cookie), and `icon.png` is the badge without its frame, for the mailer header. Mobile is everything below
  `min-[640px]`: a 20px gutter instead of 32px. Section body paragraphs are justified from 640px up
  (`min-[640px]:text-justify`; narrower, justify opens rivers) with `hyphens-auto`, which relies on
  `<html lang>`. Body paragraphs span their container's full width; only the hero's
  paragraphs stay capped (58ch, beside the stat sheet), and its tagline stays left-aligned. The page is checked down to 320px. `main` is `overflow-x-clip`, so anything too wide is
  silently cut off rather than scrolling the page: measure element rects, don't trust `scrollWidth`.
  The one other breakpoint is `min-[768px]`, for the Privacy policy's tables (`privacy_policy/_table`):
  below it a 3–4 column table is too cramped, so each row stacks into a card.
  The experience map and the MCP tool menu are WAI-ARIA
  tablists sharing `tabs_controller.js`, styled off `aria-selected`. Every panel is a **Window**
  (`px-panel`, one fixed finish); code panels are **Terminal windows** whose title bar is
  `shared/_terminal_bar`; quotes, generated text and the Privacy notice sit in a flat **Dialog box** (see `GLOSSARY.md`).

- **Turbo page cache**: Turbo Drive is on (`turbo-rails` via importmap), so Back restores a
  snapshot of the page as it was when the visitor left it, without asking the server. Anything
  JavaScript removes or changes (a dismissed Privacy notice, an opened panel) comes back from that
  snapshot unless the element is marked `data-turbo-temporary` (dropped before caching) or the change
  is undone on `turbo:before-cache`. Server-decided visibility doesn't help here: a restore never
  reaches the server.
