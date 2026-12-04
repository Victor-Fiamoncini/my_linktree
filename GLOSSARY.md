# Linktree

Victor's personal site: a pixel-art portfolio with an experience map, an MCP endpoint for hiring agents, and a contact form.

## Language

### Visual building blocks

**Window**:
A framed content panel with a single, uniform drop shadow; every panel on the site shares this one finish.
_Avoid_: Panel, card, box

**Terminal window**:
A **Window**, or a small frame nested inside one, with a title bar carrying three decorative traffic-light buttons on its left, showing code or commands.
_Avoid_: Terminal, code block, console

**Dialog box**:
A flat JRPG-style text box with a double outline, used for quotes and spoken or generated text; it is not a **Window**.
_Avoid_: Quote box, text box, callout

### Scheduling

**Booking**:
A slot on Victor's calendar that a guest reserved through this site; the site's record of it is the source of truth.
_Avoid_: Meeting, appointment, reservation

**Calendar event**:
Google Calendar's copy of a **Booking**, carrying the Google Meet link; it mirrors the **Booking** and never decides whether one exists.
_Avoid_: Meeting, event, invite

### Privacy

**Privacy notice**:
A short, dismissible **Dialog box** floating at the bottom of the viewport, shown until the visitor dismisses it, summarising what the site collects and linking to the **Privacy policy**. It informs; it never asks for consent.
_Avoid_: Cookie banner, cookie modal, consent banner, cookie popup

**Privacy policy**:
The page listing every kind of personal data the site handles, why, on what legal basis, who receives it, where, and for how long.
_Avoid_: Privacy page, terms, cookie policy
