name = "moonbitstack/moonasgi-mid"

version = "0.1.0"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonasgi"

license = "Apache-2.0"

keywords = [
  "asgi",
  "middleware",
  "cors",
  "gzip",
  "ratelimit",
  "session",
  "moonbit",
]

description = "Application-level middleware (CORS, Gzip, rate limit, session, auth) for moonbitstack/moonasgi."

source = "src"

import {
  "moonbitstack/moonasgi@0.12.0",
  "moonbitstack/moonbase@0.5.2",
  "moonbitstack/mooncrypt@0.5.3",
  "moonbitstack/moonjson@0.5.2",
  "moonbitstack/moonregex@0.2.2",
  "moonbitstack/moonward@0.3.2",
  "moonbitstack/moonzip@0.5.0",
  "moonbitlang/async@0.22.11",
}
