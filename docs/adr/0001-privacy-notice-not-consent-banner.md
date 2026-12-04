# Privacy notice, not a consent banner

The site tells first-time visitors what it collects with a dismissible **Privacy notice** and a full **Privacy policy** page, and there is deliberately no Accept/Reject choice. Everything it processes is either strictly necessary (security and session cookies, server logs, error monitoring), a preference the visitor sets themselves (theme), or something the visitor explicitly asks for (contact, booking, job match). So under the LGPD it rests on legitimate interest (Art. 7, IX) or on steps taken at the data subject's request (Art. 7, V), and what the law asks for is transparency (Art. 9), not consent. A Reject button would have changed nothing, which is misleading. Google Search Console puts nothing on the page, so it doesn't change this.

## Consequences

Adding any non-essential tracking (analytics, ad pixels, session replay, a browser-side Sentry SDK with replay) reopens this decision. At that point the notice becomes a consent banner, where rejecting is as easy as accepting, and nothing non-essential loads until the visitor consents.
