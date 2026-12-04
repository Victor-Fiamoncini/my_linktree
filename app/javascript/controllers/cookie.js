// A year-long, site-wide cookie for a visitor's own choice (theme, Privacy notice dismissal).
// Not a controller: eagerLoadControllersFrom only registers *_controller files.
const MAX_AGE = 60 * 60 * 24 * 365

export function setPreferenceCookie(name, value) {
  // `secure` only over https: browsers drop secure cookies set from plain-http origins other
  // than localhost, such as a LAN IP used to test on a phone
  const secure = location.protocol === "https:" ? "; secure" : ""

  document.cookie = `${name}=${encodeURIComponent(value)}; path=/; max-age=${MAX_AGE}; samesite=lax${secure}`
}
