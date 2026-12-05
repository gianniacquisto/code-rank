// Draws the mermaid blocks of a post page. Loaded, after the mermaid build, only where there is one.
mermaid.initialize({
  startOnLoad: false,
  securityLevel: "strict",
  // The author's diagram cannot override these with a directive of its own.
  secure: ["secure", "securityLevel", "startOnLoad", "maxTextSize", "maxEdges", "suppressErrorRendering", "themeCSS", "themeVariables", "fontFamily", "altFontFamily"]
})

document.addEventListener("turbo:load", async () => {
  await mermaid.run({ querySelector: "pre.mermaid", suppressErrors: true })

  // Links a diagram draws are links in the post too.
  for (const link of document.querySelectorAll("pre.mermaid a")) link.setAttribute("rel", "nofollow ugc")
})
