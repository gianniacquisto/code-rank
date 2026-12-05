// The post form's image input: uploads the chosen file and writes its markdown into
// the body at the cursor. Listens on the document, so it also works after a Turbo visit.

// A textarea nobody has been in has its cursor at the start. There the image goes to the end.
const visited = new WeakSet()
document.addEventListener("focusin", ({ target }) => visited.add(target))

document.addEventListener("change", async ({ target: input }) => {
  if (!input.matches("input[type=file][data-image-upload]") || !input.files[0]) return

  const file = input.files[0]
  const status = input.parentElement.querySelector("[role=status]")
  const report = (text, failed = false) => {
    status.textContent = text
    status.className = failed ? "error-messages" : ""
  }

  input.disabled = true
  report("Uploading...")
  try {
    const url = await upload(input.dataset.imageUpload, file)
    insert(document.getElementById(input.dataset.imageUploadInto), `![${altText(file.name)}](${url})`)
    report("Image added to the body.")
  } catch (error) {
    report(error.message, true)
  } finally {
    // Cleared, so choosing the same file again is a change again.
    input.value = ""
    input.disabled = false
  }
})

async function upload(address, file) {
  const data = new FormData()
  data.append("file", file)

  const response = await fetch(address, {
    method: "POST",
    body: data,
    headers: { Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
  }).catch(() => null)
  // The proxy refuses a far too large request itself, and a sign-in that ran out
  // answers with a page: neither is JSON.
  const answer = await response?.json().catch(() => null)

  if (answer?.url) return answer.url
  if (answer?.error) throw new Error(answer.error)
  if (response?.status === 413) throw new Error("The file is too large.")
  throw new Error("The upload did not work. Save your text elsewhere, reload the page and try again.")
}

// The file's name without its extension and without what would break the markdown.
function altText(name) {
  return name.replace(/\.[^.]*$/, "").replace(/[\[\]\\`<>]/g, "").replace(/\s+/g, " ").trim() || "image"
}

// On a line of its own.
function insert(textarea, markdown) {
  // The live editor, where there is one, takes it at its own cursor.
  const asked = new CustomEvent("live-editor:insert", { cancelable: true, detail: markdown })
  if (!textarea.dispatchEvent(asked)) return

  const end = textarea.value.length
  const [from, to] = visited.has(textarea) ? [textarea.selectionStart, textarea.selectionEnd] : [end, end]
  const before = from > 0 && textarea.value[from - 1] !== "\n" ? "\n" : ""

  textarea.setRangeText(`${before}${markdown}\n`, from, to, "end")
  textarea.dispatchEvent(new Event("input", { bubbles: true }))
}
