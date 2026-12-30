// tests/vectors.mjs
//
// Deterministic inputs for the static route planner. Pathnames are decoded, so
// "%" and "%2F" below are literal characters. Each suite is a full cross
// product, and no two suites share a (type, base) pair, so rows never repeat.

const FORMATS = ["file", "directory", "preserve"];
const TRAILING_SLASHES = ["always", "never", "ignore"];
const INDEX_FLAGS = [false, true];

const ROOT_BASE = ["/"];
const PREFIX_BASES = ["/claude-p", "/docs", "/docs/", "/a/b"];

const PAGE_PATHNAMES = [
  // Roots
  "",
  "/",

  // Status pages, their nested forms, and near misses
  "/3xx",
  "/404",
  "/404/",
  "/404.html",
  "/404/details",
  "/4040",
  "/500",
  "/500/",
  "/docs/404",
  "/docs/500/",

  // Depth, with and without a final slash
  "/about",
  "/about/",
  "/docs/guide",
  "/docs/guide/",
  "/a/b/c/d/e",
  "/a/b/c/d/e/",

  // Names that resemble generated index files
  "/index",
  "/index.html",
  "/docs/index",

  // Dots that may or may not be read as extensions
  "/about.html",
  "/about.html/",
  "/archive.tar.gz",
  "/feed.xml/",
  "/v1.2",
  "/v1.2/notes",
  "/ends-with-dot.",

  // Characters whose filename and URL forms differ
  "/100%",
  "/100%/",
  "/%25",
  "/a%2Fb",
  "/a%2Fb/c/",
  "/hello world",
  "/rock 'n' roll/",
  "/caf\u00e9", // precomposed
  "/cafe\u0301/", // decomposed
  "/日本語/文書",
  "/\u{1f680}/launch", // outside the BMP

  // Underscores and dotfiles
  "/_private",
  "/_astro/page/",
  "/.hidden",
  "/.well-known/security",
  "/docs/.env.local",
];

// Endpoints have no root form and no final slash.
const ENDPOINT_PATHNAMES = [
  // Without an extension
  "/api",
  "/api/status",
  "/api/v1.2/users",
  "/_internal/health",
  "/日本語/データ",

  // With one or more extensions
  "/rss.xml",
  "/data/items.json",
  "/archive.tar.gz",
  "/index.html",
  "/index.json",

  // Status names
  "/3xx",
  "/404",
  "/500",
  "/docs/404.html",

  // Dotfiles
  "/.env",
  "/.well-known/security.txt",

  // Characters whose filename and URL forms differ
  "/100%.txt",
  "/a%2Fb.json",
  "/it's here.txt",
  "/caf\u00e9.json",
];

const REDIRECT_AND_FALLBACK_PATHNAMES = [
  "",
  "/",
  "/404",
  "/500/",
  "/docs/404",
  "/old/path",
  "/old/path/",
  "/feed.xml",
  "/caf\u00e9 menu",
];

const SUITES = [
  { types: ["page"], bases: ROOT_BASE, pathnames: PAGE_PATHNAMES },
  { types: ["endpoint"], bases: ROOT_BASE, pathnames: ENDPOINT_PATHNAMES },
  {
    types: ["redirect", "fallback"],
    bases: ROOT_BASE,
    pathnames: REDIRECT_AND_FALLBACK_PATHNAMES,
  },

  // "/docs" pathnames overlap the "/docs" bases to catch prefix stripping.
  {
    types: ["page"],
    bases: PREFIX_BASES,
    pathnames: ["", "/", "/404", "/docs", "/docs/guide/", "/v1.2"],
  },
  {
    types: ["endpoint"],
    bases: PREFIX_BASES,
    pathnames: ["/rss.xml", "/docs/status"],
  },
  { types: ["redirect"], bases: PREFIX_BASES, pathnames: ["/old/path"] },
  { types: ["fallback"], bases: PREFIX_BASES, pathnames: ["/fr/about/"] },
];

function* outputOptions() {
  for (const format of FORMATS) {
    for (const trailingSlash of TRAILING_SLASHES) {
      for (const isIndex of INDEX_FLAGS) {
        yield { format, isIndex, trailingSlash };
      }
    }
  }
}

export function* vectors() {
  for (const { types, bases, pathnames } of SUITES) {
    for (const type of types) {
      for (const base of bases) {
        for (const pathname of pathnames) {
          for (const options of outputOptions()) {
            yield { pathname, base, type, ...options };
          }
        }
      }
    }
  }
}
