// The post body is a plain textarea, and typing, deleting, selecting and the clipboard
// stay the browser's. This adds a / menu of blocks, a [[ menu of what a post can link
// and Tab on list lines, nothing else.
// Listens on the document, so it also works after a Turbo visit.

const BODY = "textarea[data-post-editor]"

// markdown: what replaces the typed /query. select: what is left selected, for typing over
// (without it the cursor goes to the end). apart: needs an empty line above, or the line
// above would turn it into something else.
const ENTRIES = [
  { name: "Heading 2", markdown: "## " },
  { name: "Heading 3", markdown: "### " },
  { name: "Bulleted list", markdown: "- " },
  { name: "Numbered list", markdown: "1. " },
  { name: "Quote", markdown: "> " },
  { name: "Code block", markdown: "```\n\n```", select: "" },
  { name: "Table", markdown: "| Column | Column |\n| --- | --- |\n|  |  |", select: "Column", apart: true },
  { name: "Divider", markdown: "---\n", apart: true },
  { name: "Link", markdown: "[text](https://)", select: "text" },
  { name: "Mermaid diagram", markdown: "```mermaid\nflowchart LR\n  A --> B\n```", select: "flowchart LR\n  A --> B" },
  { name: "Image", image: true }
]

const LIST_LINE = /^( *)([-*+]|\d{1,9}[.)])(?=[ \t]|$)/
const THEMATIC_BREAK = /^ *([-*_])( *\1){2,} *$/

// The open menu: { textarea, list, links, head, tail, query, matches, active }, or null.
// links says it is the [[ menu. head is the text up to the / or [[ and tail the text
// behind it, both as they were when it opened.
let menu = null
// The longest name a save creates a technology for, see docs/technologies.md.
const NEW_NAME_LIMIT = 60
// Set by Escape, so that the next Tab leaves the textarea.
let leaving = false
// By the text a Tab started from: the lines it rewrote, and where the cursor was.
const beforeTab = new Map()

// Writes text over from..to the way typing does, so the browser's Undo takes it back.
export function replaceRange(textarea, from, to, text) {
  const previous = document.activeElement
  // Focus is not taken from a field somebody is typing in.
  const typingElsewhere = previous !== textarea && previous?.matches("textarea, input:not([type=file])")

  if (!typingElsewhere) {
    textarea.focus({ preventScroll: true })
    textarea.setSelectionRange(from, to)
    const done = text ? document.execCommand("insertText", false, text) : document.execCommand("delete")
    if (done) {
      if (previous !== textarea) {
        textarea.blur()
        previous?.focus({ preventScroll: true })
      }
      return
    }
  }

  textarea.setRangeText(text, from, to, "end")
  textarea.dispatchEvent(new Event("input", { bubbles: true }))
}

function lineStart(value, position) {
  return position === 0 ? 0 : value.lastIndexOf("\n", position - 1) + 1
}

function lineEnd(value, position) {
  const end = value.indexOf("\n", position)
  return end === -1 ? value.length : end
}

// For each line, whether it is inside a fenced code block, the closing fence included.
function codeLines(value) {
  let fence = null
  return value.split("\n").map(line => {
    const [, quotes, marker, rest] = line.match(/^((?:[ \t]*>)*)[ \t]*(?:(?:[-*+]|\d{1,9}[.)])[ \t]+)?(`{3,}|~{3,})?([^]*)$/)
    const depth = quotes.split(">").length - 1
    // A block opened in a quote ends with the quote.
    if (fence && depth < fence.depth) fence = null
    const inside = fence !== null
    if (!marker) return inside

    if (!fence) {
      if (marker[0] === "~" || !rest.includes("`")) fence = { marker, depth }
    } else if (depth === fence.depth && marker.startsWith(fence.marker) && !rest.trim()) {
      fence = null
    }
    return inside
  })
}

function lineNumber(value, position) {
  return value.slice(0, position).split("\n").length - 1
}

// cursor is where the typed / or [[ ends.
function open(textarea, cursor, links) {
  const { value } = textarea
  if (codeLines(value)[lineNumber(value, cursor)]) return
  // A block starts its line, a link goes anywhere.
  if (!links && value.slice(lineStart(value, cursor), cursor - 1).trim()) return

  const list = document.getElementById(textarea.dataset.postEditor)
  list.setAttribute("aria-label", links ? "Technologies and topics" : "Blocks")
  const head = value.slice(0, cursor)
  const tail = value.slice(cursor)
  menu = { textarea, list, links, head, tail, query: null, matches: [], active: 0 }
  update()
}

function close() {
  if (!menu) return

  menu.list.hidden = true
  menu.list.replaceChildren()
  menu.textarea.removeAttribute("aria-activedescendant")
  menu.textarea.removeAttribute("aria-controls")
  menu = null
}

// Follows the text and the cursor, and hides while nothing matches the query. A pick replaces
// the query, so it may only hold what was typed since the menu opened: the menu goes once the
// text around it changes or the cursor is anywhere but at its end.
function update() {
  const { textarea, head, tail } = menu
  const { value, selectionStart: from, selectionEnd: to } = textarea
  const atEnd = from === to && from >= head.length && value.startsWith(head) && value.slice(from) === tail
  const query = value.slice(head.length, from)
  // A bracket ends a link, so it ends its menu.
  if (!atEnd || query.includes("\n") || /^\s/.test(query) || (menu.links && /[\[\]]/.test(query))) return close()
  if (query === menu.query) return

  menu.query = query
  if (menu.links) {
    // Until the answer comes, only what still fits stays.
    show(menu.matches.filter(({ name, create }) => !create && name.toLowerCase().startsWith(query.toLowerCase())))
    fetchTargets(menu, query)
  } else {
    show(ENTRIES.filter(({ name }) => name.toLowerCase().includes(query.toLowerCase())))
  }
}

function show(matches) {
  const first = menu.list.hidden
  menu.matches = matches
  menu.active = 0
  render()
  if (first && !menu.list.hidden) menu.list.scrollIntoView({ block: "nearest" })
}

// An answer for a menu or a query that is gone by then is dropped. No answer, such
// as after a sign-in ran out, leaves nothing to pick.
async function fetchTargets(asked, query) {
  const address = `${asked.textarea.dataset.linkTargets}?${new URLSearchParams({ q: query })}`
  const targets = await fetch(address, { headers: { Accept: "application/json" } })
    .then(response => response.json())
    .catch(() => null)
  if (menu === asked && menu.query === query) show(targets ? [ ...targets, ...creation(targets, query) ] : [])
}

// The offer to create a technology, where no technology matches the query. A query that
// starts as a link does, such as topic:Web, is not a name.
function creation(targets, query) {
  const name = query.trim()
  if (!name || [ ...name ].length > NEW_NAME_LIMIT || /^(technology|topic):/i.test(name)) return []
  if (targets.some(({ type }) => type === "technology")) return []
  return [ { type: "technology", name, create: true } ]
}

function render() {
  const { textarea, list, matches, active } = menu
  list.replaceChildren(...matches.map(({ name, type, create }, index) => {
    const option = document.createElement("li")
    option.id = `${list.id}_${index}`
    option.setAttribute("role", "option")
    option.setAttribute("aria-selected", index === active)
    option.dataset.index = index
    option.textContent = create ? `Create "${name}" (unreviewed)` : name
    if (type && !create) {
      const kind = document.createElement("span")
      kind.className = "slash-menu-kind"
      kind.textContent = type
      option.append(" ", kind)
    }
    return option
  }))
  list.hidden = matches.length === 0

  if (list.hidden) {
    textarea.removeAttribute("aria-activedescendant")
    textarea.removeAttribute("aria-controls")
  } else {
    textarea.setAttribute("aria-controls", list.id)
    textarea.setAttribute("aria-activedescendant", `${list.id}_${active}`)
    list.children[active].scrollIntoView({ block: "nearest" })
  }
}

function move(step) {
  menu.active = (menu.active + step + menu.matches.length) % menu.matches.length
  render()
}

// The save creates only what it is told was picked here and is still linked.
function rememberNew(form, name) {
  const field = document.createElement("input")
  field.type = "hidden"
  field.name = "post[new_technologies][]"
  field.value = name
  form.append(field)
}

// Writes the link after the [[, which stays, over what was typed since.
function pickTarget(textarea, from, tail, { type, name, create }) {
  if (create) rememberNew(textarea.form, name)
  // Closing brackets already behind it are not doubled.
  const closed = tail.startsWith("]]")
  replaceRange(textarea, from, textarea.selectionStart, `${type}:${name}${closed ? "" : "]]"}`)
  if (closed) textarea.setSelectionRange(textarea.selectionStart + 2, textarea.selectionStart + 2)
}

function pick(index) {
  const { textarea, links, head, tail } = menu
  const entry = menu.matches[index]
  const cursor = textarea.selectionStart
  close()

  if (links) return pickTarget(textarea, head.length, tail, entry)

  const slash = head.length - 1
  if (entry.image) {
    replaceRange(textarea, slash, cursor, "")
    document.querySelector(`input[type=file][data-image-upload-into="${textarea.id}"]`)?.click()
    return
  }

  const { value } = textarea
  const start = lineStart(value, slash)
  const indent = value.slice(start, slash)
  const above = start > 0 ? value.slice(lineStart(value, start - 1), start - 1) : ""
  const gap = entry.apart && above.trim() ? "\n" : ""
  const markdown = gap + indent + entry.markdown.replaceAll("\n", `\n${indent}`)
  // A block of several lines does not take the rest of the line into its last one.
  const after = entry.markdown.includes("\n") && lineEnd(value, cursor) > cursor ? "\n" : ""

  replaceRange(textarea, start, cursor, markdown + after)

  if (entry.select === undefined) {
    textarea.setSelectionRange(start + markdown.length, start + markdown.length)
  } else if (entry.select === "") {
    // The empty line inside the fences.
    const inside = start + markdown.indexOf("\n") + 1 + indent.length
    textarea.setSelectionRange(inside, inside)
  } else {
    const selected = entry.select.replaceAll("\n", `\n${indent}`)
    const at = start + markdown.indexOf(selected)
    textarea.setSelectionRange(at, at + selected.length)
  }
}

// Indents or outdents the list lines the selection touches, by as much as puts the first
// under the item above it or back beside the one it is under. False when there is nothing
// to do, which leaves Tab to the browser.
function indent(textarea, outwards) {
  const { value, selectionStart, selectionEnd } = textarea
  const from = lineStart(value, selectionStart)
  // A selection ending at the start of a line does not take that line in.
  const last = selectionEnd > selectionStart && value[selectionEnd - 1] === "\n" ? selectionEnd - 1 : selectionEnd
  const to = lineEnd(value, last)
  const lines = value.slice(from, to).split("\n")

  const code = codeLines(value)
  const top = lineNumber(value, from)
  const listLines = lines.map((line, index) => LIST_LINE.test(line) && !THEMATIC_BREAK.test(line) && !code[top + index])
  const first = listLines.indexOf(true)
  if (first === -1) return false

  const [, spaces, marker] = lines[first].match(LIST_LINE)
  const above = value.slice(0, from).split("\n").slice(0, -1).reverse()
  const items = above.map(line => line.match(LIST_LINE)).filter(Boolean)

  let step
  if (outwards) {
    const parent = items.find(item => item[1].length < spaces.length)
    step = spaces.length - (parent ? parent[1].length : 0)
    if (step === 0) return false
  } else {
    const sibling = items.find(item => item[1].length <= spaces.length)
    // Nested text starts where the text of the item above does.
    step = (sibling ? sibling[2] : marker).length + 1
  }

  const changes = lines.map((line, index) => {
    if (!listLines[index]) return 0
    return outwards ? -Math.min(step, line.match(LIST_LINE)[1].length) : step
  })
  const text = lines.map((line, index) => changes[index] < 0 ? line.slice(-changes[index]) : " ".repeat(changes[index]) + line).join("\n")
  const total = changes.reduce((sum, change) => sum + change, 0)

  beforeTab.set(value, { rewritten: [from, to], cursor: [selectionStart, selectionEnd] })
  replaceRange(textarea, from, to, text)
  const start = Math.max(from, selectionStart + changes[0])
  textarea.setSelectionRange(start, selectionStart === selectionEnd ? start : Math.max(start, selectionEnd + total))
  return true
}

// Undo of a Tab leaves the rewritten lines selected, where the next key would replace them.
// The cursor goes back instead, once the browser has set that selection.
function restoreCursor(textarea) {
  const tab = beforeTab.get(textarea.value)
  if (!tab) return

  setTimeout(() => {
    const [from, to] = tab.rewritten
    if (textarea.selectionStart === from && textarea.selectionEnd === to) textarea.setSelectionRange(...tab.cursor)
  })
}

document.addEventListener("keydown", event => {
  const textarea = event.target
  // While an input method composes, its keys are its own.
  if (!textarea.matches?.(BODY) || event.isComposing || event.keyCode === 229) return
  if (["Shift", "Control", "Alt", "Meta"].includes(event.key)) return

  // The cursor may have moved without the page having heard of it yet.
  if (menu?.textarea === textarea) update()

  const escaped = leaving
  leaving = event.key === "Escape"
  if (event.ctrlKey || event.metaKey || event.altKey) return

  if (menu && !menu.list.hidden) {
    const action = {
      ArrowDown: () => move(1),
      ArrowUp: () => move(-1),
      Enter: () => pick(menu.active),
      Tab: () => pick(menu.active),
      Escape: close
    }[event.key]

    if (action && !(event.shiftKey && (event.key === "Enter" || event.key === "Tab"))) {
      event.preventDefault()
      action()
      return
    }
  }

  if (event.key === "Escape") close()
  if (event.key === "Tab" && !escaped && indent(textarea, event.shiftKey)) event.preventDefault()
})

document.addEventListener("input", event => {
  const textarea = event.target
  if (!textarea.matches?.(BODY)) return

  leaving = false
  if (event.inputType === "historyUndo") restoreCursor(textarea)
  if (menu?.textarea === textarea) update()
  // Only a typed slash opens it, not a pasted one.
  if (event.inputType !== "insertText") return

  const cursor = textarea.selectionStart
  if (event.data === "[" && textarea.value.slice(cursor - 2, cursor) === "[[") {
    // Over a / menu that matches nothing by now.
    if (!menu || menu.list.hidden) {
      close()
      open(textarea, cursor, true)
    }
  } else if (!menu && event.data === "/") {
    open(textarea, cursor, false)
  }
})

document.addEventListener("selectionchange", () => {
  if (menu && document.activeElement === menu.textarea) update()
})

// A press on the menu must not take the focus from the textarea.
document.addEventListener("mousedown", event => {
  leaving = false
  if (menu?.list.contains(event.target)) event.preventDefault()
})

document.addEventListener("click", event => {
  const option = menu?.list.contains(event.target) && event.target.closest("[role=option]")
  if (option) pick(Number(option.dataset.index))
})

document.addEventListener("focusout", event => {
  if (!event.target.matches?.(BODY)) return

  leaving = false
  close()
})

document.addEventListener("turbo:before-cache", close)
