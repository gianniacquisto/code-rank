// Draws the mermaid blocks of a post page. Loaded, after the mermaid build, only where there is one.

// Mermaid draws labels as HTML, which the markdown allowlist never sees. A label keeps
// text formatting only, with no attributes: no form controls, images or styles of the author's.
const LABEL_HTML = {
  ALLOWED_TAGS: ["#text", "b", "br", "code", "del", "em", "i", "p", "s", "span", "strong", "sub", "sup", "u"],
  ALLOWED_ATTR: [],
  ALLOW_ARIA_ATTR: false,
  ALLOW_DATA_ATTR: false
}

mermaid.initialize({
  startOnLoad: false,
  securityLevel: "strict",
  theme: "dark",
  dompurifyConfig: LABEL_HTML,
  // The author's diagram cannot override these with a directive or front matter of its own.
  secure: ["dompurifyConfig", "secure", "securityLevel", "theme", "startOnLoad", "maxTextSize", "maxEdges", "suppressErrorRendering", "themeCSS", "themeVariables", "fontFamily", "altFontFamily"]
})

document.addEventListener("turbo:load", async () => {
  await mermaid.run({ querySelector: "pre.mermaid", suppressErrors: true })

  // Links a diagram draws are links in the post too.
  for (const link of document.querySelectorAll("pre.mermaid a")) link.setAttribute("rel", "nofollow ugc")
})
