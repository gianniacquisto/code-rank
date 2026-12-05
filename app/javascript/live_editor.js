// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (c) 2026 Gianni Acquisto
//
// Copied from Tandem (https://github.com/gianniacquisto/tandem), commit
// c775f1f33bd2ecdba330443c9093b6343034af1d, rust/core/src/serve/static/tandem.js:
// the live editor and its slash menu. Changed here: an ES module for Turbo; only the
// blocks Code Rank's renderer draws; "Mermaid diagram" and "Image..." in the menu,
// which stays shut in code; an insert for image_upload.js; the cursor kept while
// the focus is elsewhere; deleting, replacing, copying and dragging done on the
// markdown rather than by the browser; no inline style attributes.
//
// One editable surface holding a post's plain markdown. Every line is styled as the
// page it makes (headings large, bold bold, bullets as bullets) with its markers
// hidden, except the line the cursor is in, which shows them. The hidden textarea in
// the form stays the one source of truth: each edit writes the text into it and
// fires its `input`. Without script, or without plaintext editing, the textarea is
// the editor.

let lives = []

function esc(text) {
  // Quotes too, since one use is an attribute.
  return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

function marker(text) {
  return '<span class="lp__m">' + esc(text) + '</span>';
}

// Bold, italic, strike, code and links inside one line.
var INLINE = /(`[^`\n]+`)|(\*\*[^*\n]+\*\*)|(~~[^~\n]+~~)|(\*[^*\n]+\*)|(\b_[^_\n]+_\b)|(\[[^\]\n]+\]\([^)\n]+\))/g;

function inline(source) {
  var out = '';
  var last = 0;
  var match;
  INLINE.lastIndex = 0;
  while ((match = INLINE.exec(source))) {
    out += esc(source.slice(last, match.index));
    var token = match[0];
    if (match[1]) {
      out += '<span class="lp__code">' + marker('`') + esc(token.slice(1, -1)) + marker('`') + '</span>';
    } else if (match[2]) {
      out += '<strong>' + marker('**') + esc(token.slice(2, -2)) + marker('**') + '</strong>';
    } else if (match[3]) {
      out += '<s>' + marker('~~') + esc(token.slice(2, -2)) + marker('~~') + '</s>';
    } else if (match[4] || match[5]) {
      out += '<em>' + marker(token.charAt(0)) + esc(token.slice(1, -1)) + marker(token.charAt(0)) + '</em>';
    } else {
      var close = token.indexOf('](');
      out += '<span class="lp__link">' + marker('[') + esc(token.slice(1, close)) +
        marker(token.slice(close)) + '</span>';
    }
    last = match.index + token.length;
  }
  return out + esc(source.slice(last));
}

var HEADING = /^(#{1,6})( +)(.*)$/;
var RULE = /^\s*([-*_])(\s*\1){2,}\s*$/;
var BULLET = /^(\s*)([-*+])( +)(\[[ xX]\] +)?(.*)$/;
var NUMBER = /^(\s*)(\d+)([.)])( +)(.*)$/;
var QUOTE = /^(>+)( ?)(.*)$/;
var FENCE = /^\s*(```|~~~)/;

// The column a run of leading whitespace reaches; a tab counts to the next
// multiple of four.
function columnOf(space) {
  var col = 0;
  for (var i = 0; i < space.length; i += 1) {
    col = space.charAt(i) === '\t' ? col + 4 - (col % 4) : col + 1;
  }
  return col;
}

// A list line's place in its list: its indent, its content column (the
// CommonMark rule: indent plus marker width plus spaces) and, for a number,
// its value. Null for any other line.
function listLine(line) {
  if (RULE.test(line)) return null;
  var m = BULLET.exec(line);
  if (m) {
    var indent = columnOf(m[1]);
    return { indent: indent, content: indent + m[2].length + m[3].length, num: null };
  }
  m = NUMBER.exec(line);
  if (!m) return null;
  var at = columnOf(m[1]);
  return { indent: at, content: at + m[2].length + m[3].length + m[4].length, num: parseInt(m[2], 10) };
}

function alpha(n) {
  var out = '';
  while (n > 0) {
    n -= 1;
    out = String.fromCharCode(97 + (n % 26)) + out;
    n = Math.floor(n / 26);
  }
  return out;
}

function roman(n) {
  var table = [[1000, 'm'], [900, 'cm'], [500, 'd'], [400, 'cd'], [100, 'c'], [90, 'xc'],
    [50, 'l'], [40, 'xl'], [10, 'x'], [9, 'ix'], [5, 'v'], [4, 'iv'], [1, 'i']];
  var out = '';
  for (var i = 0; i < table.length; i += 1) {
    while (n >= table[i][0]) {
      out += table[i][1];
      n -= table[i][0];
    }
  }
  return out;
}

// The label a numbered item draws at a depth: decimal, lower-alpha, then
// lower-roman, cycling. Empty where the digits as written stay.
function numberLabel(depth, value, delimiter) {
  var level = depth % 3;
  if (level === 0 || value < 1 || value > 3999) return '';
  return (level === 1 ? alpha(value) : roman(value)) + delimiter;
}

function lineHtml(line, label) {
  var m;
  if ((m = HEADING.exec(line))) {
    return ['lp__line--h' + m[1].length, marker(m[1] + m[2]) + inline(m[3])];
  }
  if (RULE.test(line)) return ['lp__line--rule', esc(line)];
  if ((m = BULLET.exec(line))) {
    if (m[4]) {
      // A task line has no dot: its box is drawn over the `[ ]` characters.
      var done = m[4].charAt(1) !== ' ';
      return ['lp__line--task' + (done ? ' lp__line--done' : ''),
        marker(m[1]) + marker(m[2] + m[3]) + '<span class="lp__task">' + esc(m[4]) + '</span>' + inline(m[5])];
    }
    return ['lp__line--bullet', marker(m[1]) + marker(m[2] + m[3]) + inline(m[5])];
  }
  if ((m = NUMBER.exec(line))) {
    var digits = esc(m[2] + m[3] + m[4]);
    var num = label
      ? '<span class="lp__num" data-label="' + esc(label) + '"><span class="lp__digits">' + digits + '</span></span>'
      : '<span class="lp__num">' + digits + '</span>';
    return ['lp__line--number', marker(m[1]) + num + inline(m[5])];
  }
  if ((m = QUOTE.exec(line))) {
    return ['lp__line--quote', marker(m[1] + m[2]) + inline(m[3])];
  }
  return ['', inline(line)];
}

var SLASH_DESCRIPTION = 'Type / to insert a block or command';

function Live(root, store) {
  this.root = root;
  this.store = store;
  this.text = store.value;
  this.composing = false;
  this.dragging = false;
  this.activeLine = -1;
  this.menu = null;
  // Where the cursor last was, kept while the focus is elsewhere. Null until it has been in.
  this.caret = null;
  this.history = [{ text: this.text, start: 0, end: 0, at: 0 }];
  this.position = 0;
  this.bind();
  this.render(null);
}

Live.prototype.lineIndex = function (offset) {
  return this.text.slice(0, offset).split('\n').length - 1;
};

Live.prototype.render = function (selection) {
  var lines = this.text.split('\n');
  var caret = selection ? (selection.backward ? selection.start : selection.end) : null;
  this.activeLine = caret === null ? -1 : this.lineIndex(caret);
  var fenced = false;
  var html = '';
  // The open list items, outermost first, and per depth the run of numbers
  // the last item there belongs to (its first value and its index).
  var stack = [];
  var runs = [];
  for (var i = 0; i < lines.length; i += 1) {
    var line = lines[i];
    var classes = 'lp__line';
    var body;
    var nest = '';
    if (FENCE.test(line)) {
      stack = [];
      runs = [];
      fenced = !fenced;
      classes += ' lp__line--fence';
      body = esc(line);
    } else if (fenced) {
      classes += ' lp__line--code';
      body = esc(line);
    } else {
      var item = listLine(line);
      var label = '';
      var depth = 0;
      if (item) {
        while (stack.length && stack[stack.length - 1].content > item.indent) stack.pop();
        depth = stack.length;
        stack.push(item);
        runs.length = depth + 1;
        var run = runs[depth];
        if (item.num === null) {
          runs[depth] = null;
        } else {
          if (run) run.index += 1;
          else run = runs[depth] = { first: item.num, index: 0 };
          label = numberLabel(depth, run.first + run.index, NUMBER.exec(line)[3]);
        }
        classes += ' lp__line--list lp__line--d' + (depth % 3);
        // Not a style attribute, which the Content Security Policy refuses.
        nest = ' data-depth="' + depth + '"';
      } else if (line.trim() !== '' && stack.length && columnOf(/^\s*/.exec(line)[0]) < stack[0].content) {
        stack = [];
        runs = [];
      }
      var parts = lineHtml(line, label);
      classes += parts[0] ? ' ' + parts[0] : '';
      body = parts[1];
    }
    if (i === this.activeLine) {
      classes += ' lp__line--active';
      // The hint rides the caret's own empty line, never a code line.
      if (line === '' && !fenced) classes += ' lp__line--hint';
    }
    html += '<span class="' + classes + '"' + nest + '>' + body + '\n</span>';
  }
  this.root.innerHTML = html;
  var nested = this.root.querySelectorAll('[data-depth]');
  for (var n = 0; n < nested.length; n += 1) nested[n].style.setProperty('--depth', nested[n].getAttribute('data-depth'));
  if (selection) {
    this.caret = selection;
    this.select(selection.start, selection.end, selection.backward);
  }
};

Live.prototype.read = function () {
  var text = this.root.textContent;
  return text.charAt(text.length - 1) === '\n' ? text.slice(0, -1) : text;
};

Live.prototype.selection = function () {
  var sel = window.getSelection();
  if (!sel.rangeCount || !this.root.contains(sel.anchorNode)) return null;
  var range = sel.getRangeAt(0);
  var before = document.createRange();
  before.selectNodeContents(this.root);
  before.setEnd(range.startContainer, range.startOffset);
  var start = before.toString().length;
  // The focus end is where the human is extending, so the line it sits in is
  // the active one, and a re-draw must keep the anchor where it was.
  var backward = !sel.isCollapsed && sel.focusNode === range.startContainer &&
    sel.focusOffset === range.startOffset &&
    !(sel.anchorNode === range.startContainer && sel.anchorOffset === range.startOffset);
  var end = start + range.toString().length;
  if (!this.composing && end > start && this.lineIndex(start) !== this.lineIndex(end)) {
    start = this.reach(start);
    end = this.reach(end);
  }
  return { start: start, end: end, backward: backward };
};

// The browser's selection stops at the text it draws, so across lines (Select
// All, a drag over whole lines) it leaves out the markers hidden at a line's
// edge. An end with only those between it and the edge moves to the edge.
Live.prototype.reach = function (offset) {
  if (offset > this.text.length) return offset;
  var line = this.lineBounds(offset);
  var row = this.root.children[this.lineIndex(offset)];
  if (!row) return offset;
  if (hiddenText(row, 0, offset - line.from)) return line.from;
  if (hiddenText(row, offset - line.from, line.to - line.from)) return line.to;
  return offset;
};

// True when none of a line's characters from..to is drawn.
function hiddenText(row, from, to) {
  var walker = document.createTreeWalker(row, NodeFilter.SHOW_TEXT);
  var seen = 0;
  var node;
  while (seen < to && (node = walker.nextNode())) {
    var next = seen + node.nodeValue.length;
    if (next > from && node.parentNode.getClientRects().length) return false;
    seen = next;
  }
  return true;
}

// A position that sits exactly between two text nodes belongs to the later
// one: the cursor after a line's trailing newline is the start of the next
// line, and the browser would otherwise draw it, and type into it, at the
// end of the line above.
Live.prototype.select = function (start, end, backward) {
  var walker = document.createTreeWalker(this.root, NodeFilter.SHOW_TEXT);
  var seen = 0;
  var node;
  var last = null;
  var from = null;
  var to = null;
  while ((node = walker.nextNode())) {
    var length = node.nodeValue.length;
    if (from === null && start < seen + length) from = { node: node, offset: start - seen };
    if (to === null && end < seen + length) to = { node: node, offset: end - seen };
    last = { node: node, offset: length };
    if (from && to) break;
    seen += length;
  }
  if (!last) return;
  var open = from || last;
  var close = to || last;
  var sel = window.getSelection();
  // The anchor stays where the selection began, so Shift+Arrow and a drag
  // keep extending from the same end after a re-draw.
  if (backward) {
    sel.setBaseAndExtent(close.node, close.offset, open.node, open.offset);
  } else {
    sel.setBaseAndExtent(open.node, open.offset, close.node, close.offset);
  }
};

Live.prototype.sync = function () {
  this.store.value = this.text;
  this.store.dispatchEvent(new Event('input', { bubbles: true }));
};

// Every change goes through here: record it, write it, draw it.
// `away` keeps the page's focus and selection where they are.
Live.prototype.set = function (text, selection, away) {
  if (text !== this.text) {
    this.text = text;
    var now = Date.now();
    var top = this.history[this.position];
    var entry = { text: text, start: selection.start, end: selection.end, at: now };
    // Typing in a burst is one undo step.
    if (this.position > 0 && now - top.at < 600 && this.position === this.history.length - 1) {
      this.history[this.position] = entry;
    } else {
      this.history = this.history.slice(0, this.position + 1);
      this.history.push(entry);
      this.position = this.history.length - 1;
    }
    this.sync();
  }
  this.caret = selection;
  this.render(away ? null : selection);
  if (!away) this.reveal();
};

Live.prototype.travel = function (step) {
  var next = this.position + step;
  if (next < 0 || next >= this.history.length) return;
  this.position = next;
  var state = this.history[next];
  this.text = state.text;
  this.sync();
  this.render({ start: state.start, end: state.end });
  this.reveal();
};

// Where the cursor is drawn. A cursor on an empty line has no box of its own,
// so the line's is borrowed. Null without a cursor.
function caretRect() {
  var sel = window.getSelection();
  if (!sel.focusNode) return null;
  var range = document.createRange();
  range.setStart(sel.focusNode, sel.focusOffset);
  var rect = range.getBoundingClientRect();
  if (rect.height) return rect;
  var node = sel.focusNode;
  var el = node.nodeType === 1 ? node : node.parentNode;
  var box = el && el.getBoundingClientRect ? el.getBoundingClientRect() : null;
  return box && box.height ? { left: box.left, top: box.top, bottom: box.bottom } : rect;
}

// The browser scrolls to the cursor only after an edit of its own.
Live.prototype.reveal = function () {
  var rect = caretRect();
  if (!rect) return;
  var margin = 24;
  if (rect.bottom > window.innerHeight) window.scrollBy(0, rect.bottom - window.innerHeight + margin);
  else if (rect.top < 0) window.scrollBy(0, rect.top - margin);
};

Live.prototype.replace = function (start, end, insert, caretAt) {
  var text = this.text.slice(0, start) + insert + this.text.slice(end);
  var at = caretAt === undefined ? start + insert.length : caretAt;
  this.set(text, { start: at, end: at });
};

// A click on a drawn box flips `[ ]` and `[x]` in the text. The mousedown is
// held back so the caret stays put and the line stays rendered; the active
// line shows raw markdown, so a click there is an ordinary caret click.
Live.prototype.toggleTask = function (event) {
  var box = event.target.closest ? event.target.closest('.lp__task') : null;
  if (!box || !this.root.contains(box) || box.closest('.lp__line--active')) return false;
  event.preventDefault();
  var before = document.createRange();
  before.selectNodeContents(this.root);
  before.setEnd(box, 0);
  var at = before.toString().length + 1;
  var sel = this.selection();
  // Its own undo step, never folded into a burst of typing before it.
  this.history[this.position].at = 0;
  this.replace(at, at + 1, this.text.charAt(at) === ' ' ? 'x' : ' ', sel ? sel.start : at);
  return true;
};

Live.prototype.lineBounds = function (offset) {
  var from = offset > 0 ? this.text.lastIndexOf('\n', offset - 1) + 1 : 0;
  var to = this.text.indexOf('\n', offset);
  return { from: from, to: to === -1 ? this.text.length : to };
};

Live.prototype.bind = function () {
  var self = this;
  var root = this.root;

  root.addEventListener('compositionstart', function () {
    // Read before composing is set: only then does a selection across lines
    // reach the markers hidden at its ends (Select All from the last line).
    var selection = self.chosen();
    self.composing = true;
    self.composedOver = selection && selection.start !== selection.end ? selection : null;
  });
  root.addEventListener('compositionend', function (event) {
    self.composing = false;
    // A composition cannot be refused, and over a selection the browser has
    // taken hidden markers with it: redo it on the text.
    var over = self.composedOver;
    self.composedOver = null;
    if (over) self.replace(over.start, over.end, event.data);
    else self.changed();
  });

  root.addEventListener('beforeinput', function (event) { self.edit(event); });
  root.addEventListener('copy', function (event) { self.copy(event); });
  root.addEventListener('cut', function (event) { self.cut(event); });
  root.addEventListener('dragstart', function (event) { self.dragStart(event); });
  root.addEventListener('drop', function (event) { self.drop(event); });
  root.addEventListener('dragend', function () { self.dragEnd(); });

  root.addEventListener('input', function (event) {
    if (self.composing || event.isComposing) return;
    self.changed();
    self.menuInput(event);
  });

  // Leaving the editor shuts the menu; a click on the menu itself does not
  // blur, its mousedown is held back.
  root.addEventListener('blur', function () {
    self.escaped = false;
    self.menuClose();
  });

  // A drag is left alone until the button is up: a re-draw under the pointer
  // would cut the selection short.
  root.addEventListener('mousedown', function (event) {
    if (self.toggleTask(event)) return;
    self.dragging = true;
  });

  // Focused by the keyboard or the label, the cursor goes back where it was.
  root.addEventListener('focus', function () {
    if (!self.dragging && self.caret) self.render(self.caret);
  });

  root.addEventListener('keydown', function (event) {
    // keyCode 229 is a key an input method has taken: Safari sends the Return
    // that confirms a candidate after the composition has ended.
    var typing = !self.composing && !event.isComposing && event.keyCode !== 229;
    if (self.menu && typing && self.menuKey(event)) return;
    var meta = event.metaKey || event.ctrlKey;
    var key = event.key.toLowerCase();
    // Escape arms the next key: Tab then leaves the editor instead of
    // indenting. A bare modifier neither arms nor disarms.
    var armed = false;
    if (!/^(Shift|Control|Alt|Meta)$/.test(event.key)) {
      armed = self.escaped;
      self.escaped = false;
    }
    if (event.key === 'Escape' && typing) {
      self.escaped = true;
      return;
    }
    if (event.key === 'Tab' && typing && !meta && !event.altKey) {
      if (!armed) self.tab(event);
      return;
    }
    if (event.key === 'Backspace' && typing && !meta && !event.altKey && !event.shiftKey) {
      self.backspace(event);
      return;
    }
    if (meta && key === 'z') {
      event.preventDefault();
      self.travel(event.shiftKey ? 1 : -1);
      return;
    }
    if (meta && key === 'y') {
      event.preventDefault();
      self.travel(1);
      return;
    }
    if (meta && (key === 'b' || key === 'i')) {
      event.preventDefault();
      self.wrap(key === 'b' ? '**' : '*');
      return;
    }
    if (event.key === 'Enter' && typing && !event.shiftKey && !meta) self.enter(event);
  });
};

// The caret moved: draw the line it is in with its markers.
Live.prototype.follow = function () {
  if (document.activeElement !== this.root || this.composing || this.dragging) return;
  var selection = this.selection();
  if (!selection) return;
  var caret = selection.backward ? selection.start : selection.end;
  if (this.lineIndex(caret) !== this.activeLine) this.render(selection);
};

// MARK: - Edits
//
// Off the caret's line the markers are hidden, and the browser's own editing and
// copying leave them out or take them along. So whatever removes, replaces, moves
// or copies text is done on the markdown by offsets and drawn. Typing at a bare
// cursor, and deleting inside the cursor's line, stay the browser's, which also
// gives its menus an Undo to ask for.

// The offset in the text of a position in the editor.
function offsetOf(root, node, offset) {
  var range = document.createRange();
  range.selectNodeContents(root);
  range.setEnd(node, offset);
  return range.toString().length;
}

// The selection kept inside the text: the editor draws one newline more.
Live.prototype.chosen = function () {
  var selection = this.selection();
  if (!selection) return null;
  selection.start = Math.min(selection.start, this.text.length);
  selection.end = Math.min(selection.end, this.text.length);
  return selection;
};

// True for a delete at a bare cursor that stays inside its line. The cursor's
// line draws all its markers, so the browser's own delete (a character, a whole
// emoji, a word, to the line's edge) is right there and stays the browser's.
// Only at a line break, where the neighbouring line hides its markers, is the
// delete done on the text.
Live.prototype.inLine = function (type) {
  if (type === 'deleteByCut' || type === 'deleteByDrag') return false;
  var selection = this.chosen();
  if (!selection || selection.start !== selection.end) return false;
  var line = this.lineBounds(selection.start);
  if (/Backward$/.test(type)) return selection.start > line.from;
  if (/Forward$/.test(type)) return selection.start < line.to;
  return true;
};

Live.prototype.edit = function (event) {
  var type = event.inputType;
  // A composition's own steps are left to it (Safari lets them be refused).
  if (!event.cancelable || this.composing || /Composition/.test(type)) return;
  if (type === 'insertText' && this.typing(event)) return;
  if (type.indexOf('delete') === 0 && this.inLine(type)) return;
  event.preventDefault();
  if (type === 'historyUndo') return this.travel(-1);
  if (type === 'historyRedo') return this.travel(1);
  // A drag that moved the selection out of the editor.
  if (type === 'deleteByDrag') {
    var moved = this.dragged;
    this.dragEnd();
    if (moved) this.step(moved.start, moved.end, '');
    return;
  }
  var selection = this.chosen();
  if (!selection) return;
  var range = selection;
  var insert = '';
  if (type.indexOf('insert') === 0) {
    insert = type === 'insertLineBreak' || type === 'insertParagraph' ? '\n'
      : event.data || (event.dataTransfer && event.dataTransfer.getData('text/plain'));
    if (!insert) return;
    insert = insert.replace(/\r\n?/g, '\n');
  } else if (type.indexOf('delete') !== 0) {
    return;
  } else if (range.start === range.end) {
    // At a line break the break alone goes.
    range = /Forward$/.test(type)
      ? { start: range.start, end: Math.min(range.start + 1, this.text.length) }
      : { start: Math.max(range.start - 1, 0), end: range.start };
    if (range.start === range.end) return;
  }
  this.replace(range.start, range.end, insert);
  this.menuInput({ inputType: type, data: event.data });
};

// True for text typed at a bare cursor, which replaces nothing. Several lines in
// one insertion (dictation, a text expander) are not: the browser would wrap them
// in elements, and the text read back would lose the breaks.
Live.prototype.typing = function (event) {
  var selection = this.selection();
  var range = event.getTargetRanges()[0];
  return !!selection && selection.start === selection.end && (!range || range.collapsed) &&
    !!event.data && !/[\r\n]/.test(event.data);
};

// A replacement that is one undo step.
Live.prototype.step = function (start, end, insert) {
  this.history[this.position].at = 0;
  this.replace(start, end, insert);
  this.history[this.position].at = 0;
};

// The clipboard gets the markdown, not the page it is drawn as. Answers what
// was copied, or null.
Live.prototype.copy = function (event) {
  var selection = this.chosen();
  if (!selection || selection.start === selection.end) return null;
  event.preventDefault();
  event.clipboardData.setData('text/plain', this.text.slice(selection.start, selection.end));
  return selection;
};

Live.prototype.cut = function (event) {
  var selection = this.copy(event);
  if (!selection) return;
  this.step(selection.start, selection.end, '');
  this.menuInput({ inputType: 'deleteByCut' });
};

// A dragged selection carries its markdown, and only that.
Live.prototype.dragStart = function (event) {
  var selection = this.chosen();
  this.dragged = selection && selection.start !== selection.end ? selection : null;
  if (!this.dragged) return;
  event.dataTransfer.clearData();
  event.dataTransfer.setData('text/plain', this.text.slice(selection.start, selection.end));
};

// No mouseup ends a native drag.
Live.prototype.dragEnd = function () {
  this.dragged = null;
  this.dragging = false;
};

Live.prototype.offsetAt = function (x, y) {
  var node = null;
  var offset = 0;
  if (document.caretPositionFromPoint) {
    var position = document.caretPositionFromPoint(x, y);
    if (position) { node = position.offsetNode; offset = position.offset; }
  } else {
    var range = document.caretRangeFromPoint(x, y);
    if (range) { node = range.startContainer; offset = range.startOffset; }
  }
  if (!node || !this.root.contains(node)) return null;
  return Math.min(offsetOf(this.root, node, offset), this.text.length);
};

// A drop moves the editor's own selection (Alt or Control copies it) and puts
// anything else in where it lands, as one undo step.
Live.prototype.drop = function (event) {
  event.preventDefault();
  var from = event.altKey || event.ctrlKey ? null : this.dragged;
  this.dragEnd();
  var insert = event.dataTransfer.getData('text/plain').replace(/\r\n?/g, '\n');
  var at = this.offsetAt(event.clientX, event.clientY);
  if (!insert || at === null || (from && at >= from.start && at <= from.end)) return;
  var text = this.text;
  if (from) {
    text = text.slice(0, from.start) + text.slice(from.end);
    if (at > from.end) at -= from.end - from.start;
  }
  this.root.focus();
  this.history[this.position].at = 0;
  this.set(text.slice(0, at) + insert + text.slice(at), { start: at, end: at + insert.length });
  this.history[this.position].at = 0;
};

// The editor's text after a native edit.
Live.prototype.changed = function () {
  var selection = this.selection() || { start: this.text.length, end: this.text.length };
  this.set(this.read(), selection);
};

// Bold or italic around the selection; around the cursor when it is bare.
Live.prototype.wrap = function (mark) {
  var selection = this.selection();
  if (!selection) return;
  var chosen = this.text.slice(selection.start, selection.end);
  var text = this.text.slice(0, selection.start) + mark + chosen + mark + this.text.slice(selection.end);
  this.set(text, { start: selection.start + mark.length, end: selection.end + mark.length });
};

// Return starts a new line. In a list it carries the list on, and on an
// empty item it ends the list (a nested one outdents). The editor writes the
// newline itself rather than leave it to the browser, so it lands the same
// way everywhere.
Live.prototype.enter = function (event) {
  var selection = this.selection();
  if (!selection) return;
  event.preventDefault();
  if (selection.start === selection.end) {
    var result = enterList(this.text, selection.start);
    if (result) {
      this.commit(result, selection, false);
      return;
    }
  }
  this.replace(selection.start, selection.end, '\n');
};

// Markdown on a line of its own at the cursor, or at the end when the cursor
// has never been in. One undo step.
Live.prototype.insert = function (markdown) {
  var at = this.caret || { start: this.text.length, end: this.text.length };
  var before = at.start > 0 && this.text.charAt(at.start - 1) !== '\n' ? '\n' : '';
  var added = before + markdown + '\n';
  var after = at.start + added.length;
  this.history[this.position].at = 0;
  this.set(this.text.slice(0, at.start) + added + this.text.slice(at.end), { start: after, end: after },
    document.activeElement !== this.root);
  this.history[this.position].at = 0;
};

// MARK: - List indent

var BLANK = /^\s*$/;
var TAB_WIDTH = 4;

// One list change as its own undo step, caret kept.
Live.prototype.commit = function (result, selection, step) {
  if (step !== false) this.history[this.position].at = 0;
  this.set(result.text, { start: result.start, end: result.end, backward: selection.backward });
  this.history[this.position].at = 0;
};

// Tab and Shift+Tab: indent or outdent, and never leave the editor.
Live.prototype.tab = function (event) {
  var selection = this.selection();
  if (!selection) return;
  event.preventDefault();
  var result = indentKey(this.text, selection.start, selection.end, event.shiftKey ? -1 : 1);
  if (result) this.commit(result, selection);
};

// Backspace at an item's content column outdents or removes the marker.
Live.prototype.backspace = function (event) {
  var selection = this.selection();
  if (!selection || selection.start !== selection.end) return;
  var result = backspaceList(this.text, selection.start);
  if (!result) return;
  event.preventDefault();
  this.commit(result, selection);
};

// The width a run of leading whitespace draws at: a tab runs to the next
// multiple of four.
function indentWidth(ws) {
  var width = 0;
  for (var i = 0; i < ws.length; i += 1) {
    width = ws.charAt(i) === '\t' ? width + TAB_WIDTH - (width % TAB_WIDTH) : width + 1;
  }
  return width;
}

function lineIndent(line) {
  return indentWidth(/^[ \t]*/.exec(line)[0]);
}

// A list line's parts, or null. `content` is the column its text starts at,
// which is where a child begins.
function listParts(line) {
  var m = BULLET.exec(line);
  if (m) {
    var bullet = indentWidth(m[1]);
    return { kind: 'bullet', indent: bullet, lead: m[1].length, content: bullet + m[2].length + m[3].length, body: m[5], box: !!m[4], marker: m[2], gap: m[3] };
  }
  m = NUMBER.exec(line);
  if (m) {
    var number = indentWidth(m[1]);
    return { kind: 'number', indent: number, lead: m[1].length, content: number + m[2].length + m[3].length + m[4].length, body: m[5], number: Number(m[2]), digits: m[2].length, sep: m[3], gap: m[4] };
  }
  return null;
}

// Which lines sit in a fenced block, fence lines included.
function fenceMask(lines) {
  var mask = [];
  var open = false;
  for (var i = 0; i < lines.length; i += 1) {
    if (FENCE.test(lines[i])) {
      open = !open;
      mask.push(true);
    } else {
      mask.push(open);
    }
  }
  return mask;
}

// The nearest list line above at the same indent, or -1.
function previousSibling(lines, fenced, at, indent) {
  for (var i = at - 1; i >= 0; i -= 1) {
    if (fenced[i]) return -1;
    if (BLANK.test(lines[i])) continue;
    var here = lineIndent(lines[i]);
    if (here > indent) continue;
    return here === indent && listParts(lines[i]) ? i : -1;
  }
  return -1;
}

// The nearest list line above at a lesser indent, or -1.
function parentLine(lines, fenced, at, indent) {
  for (var i = at - 1; i >= 0; i -= 1) {
    if (fenced[i]) return -1;
    if (BLANK.test(lines[i])) continue;
    if (lineIndent(lines[i]) < indent) return listParts(lines[i]) ? i : -1;
  }
  return -1;
}

// The last line of an item's children: the following lines indented deeper.
function childrenEnd(lines, fenced, at) {
  var base = lineIndent(lines[at]);
  var j = at + 1;
  while (j < lines.length && !BLANK.test(lines[j]) && !fenced[j] && lineIndent(lines[j]) > base) j += 1;
  return j - 1;
}

// A cursor's column on a line whose first `before` characters became `after`.
function shiftCursors(cursors, line, before, after) {
  for (var i = 0; i < cursors.length; i += 1) {
    if (cursors[i].l !== line) continue;
    cursors[i].c = cursors[i].c >= before ? cursors[i].c + after - before : Math.min(cursors[i].c, after);
  }
}

// Lines from..to take `delta` columns of indent (leading whitespace written
// as spaces); blank lines stay.
function moveLines(ctx, from, to, delta) {
  for (var i = from; i <= to; i += 1) {
    if (BLANK.test(ctx.lines[i])) continue;
    var ws = /^[ \t]*/.exec(ctx.lines[i])[0];
    var width = Math.max(0, indentWidth(ws) + delta);
    var pad = '';
    for (var k = 0; k < width; k += 1) pad += ' ';
    ctx.lines[i] = pad + ctx.lines[i].slice(ws.length);
    shiftCursors(ctx.cursors, i, ws.length, pad.length);
  }
}

// The consecutive numbered siblings at one indent around a line, children
// between them allowed, renumbered from the first item's number (1 when the
// first item is one the edit just moved).
function renumberRun(ctx, at, fresh) {
  var lines = ctx.lines;
  var item = listParts(lines[at]);
  if (!item || item.kind !== 'number' || ctx.fenced[at]) return;
  var run = [at];
  var i;
  for (i = at - 1; i >= 0; i -= 1) {
    if (BLANK.test(lines[i]) || ctx.fenced[i]) break;
    var above = lineIndent(lines[i]);
    if (above > item.indent) continue;
    var up = listParts(lines[i]);
    if (above < item.indent || !up || up.kind !== 'number') break;
    run.unshift(i);
  }
  for (i = at + 1; i < lines.length; i += 1) {
    if (BLANK.test(lines[i]) || ctx.fenced[i]) break;
    var below = lineIndent(lines[i]);
    if (below > item.indent) continue;
    var down = listParts(lines[i]);
    if (below < item.indent || !down || down.kind !== 'number') break;
    run.push(i);
  }
  var first = listParts(lines[run[0]]);
  var next = fresh[run[0]] ? 1 : first.number;
  for (i = 0; i < run.length; i += 1) {
    var part = listParts(lines[run[i]]);
    var digits = String(next + i);
    if (part.number !== next + i || part.digits !== digits.length) {
      var lead = lines[run[i]].slice(0, part.lead);
      lines[run[i]] = lead + digits + lines[run[i]].slice(part.lead + part.digits);
      shiftCursors(ctx.cursors, run[i], part.lead + part.digits, part.lead + digits.length);
    }
  }
}

// Runs `change` over the lines of a text with the selection as line and
// column pairs, renumbers what it names, and answers the new text and
// selection, or null when nothing moved.
function listEdit(text, start, end, change) {
  var lines = text.split('\n');
  var starts = [];
  var offset = 0;
  for (var i = 0; i < lines.length; i += 1) {
    starts.push(offset);
    offset += lines[i].length + 1;
  }
  function at(off) {
    var l = lines.length - 1;
    while (starts[l] > off) l -= 1;
    return { l: l, c: off - starts[l] };
  }
  var ctx = { lines: lines, fenced: fenceMask(lines), cursors: [at(start), at(end)] };
  ctx.a = ctx.cursors[0].l;
  ctx.b = ctx.cursors[1].l;
  if (ctx.b > ctx.a && ctx.cursors[1].c === 0) ctx.b -= 1;
  var plan = change(ctx);
  if (!plan) return null;
  for (var k = 0; k < plan.anchors.length; k += 1) {
    var anchor = plan.anchors[k];
    if (anchor >= 0 && anchor < ctx.lines.length) renumberRun(ctx, anchor, plan.fresh || {});
  }
  var out = ctx.lines.join('\n');
  if (out === text) return null;
  var base = [];
  var sum = 0;
  for (var j = 0; j < ctx.lines.length; j += 1) {
    base.push(sum);
    sum += ctx.lines[j].length + 1;
  }
  return {
    text: out,
    start: base[ctx.cursors[0].l] + ctx.cursors[0].c,
    end: base[ctx.cursors[1].l] + ctx.cursors[1].c
  };
}

// Tab (direction 1) or Shift+Tab (-1) over the selection. A list item moves
// to its previous sibling's content column, or to its parent's indent, with
// its children; anything else, and anything in a fence, moves four spaces.
function indentKey(text, start, end, direction) {
  return listEdit(text, start, end, function (ctx) {
    var lines = ctx.lines;
    var item = ctx.fenced[ctx.a] ? null : listParts(lines[ctx.a]);
    var i;
    if (item) {
      var delta;
      if (direction > 0) {
        var sibling = previousSibling(lines, ctx.fenced, ctx.a, item.indent);
        if (sibling < 0) return null;
        delta = listParts(lines[sibling]).content - item.indent;
      } else {
        if (item.indent === 0) return null;
        var parent = parentLine(lines, ctx.fenced, ctx.a, item.indent);
        delta = parent < 0 ? -item.indent : lineIndent(lines[parent]) - item.indent;
      }
      var last = childrenEnd(lines, ctx.fenced, ctx.b);
      var fresh = {};
      for (i = ctx.a; i <= ctx.b; i += 1) fresh[i] = true;
      var after = last + 1;
      while (after < lines.length && BLANK.test(lines[after])) after += 1;
      moveLines(ctx, ctx.a, last, delta);
      var anchors = [after, ctx.a - 1];
      for (i = ctx.a; i <= ctx.b; i += 1) anchors.push(i);
      return { anchors: anchors, fresh: fresh };
    }
    if (ctx.a === ctx.b && direction > 0) {
      var row = lines[ctx.a];
      var from = ctx.cursors[0];
      var to = ctx.cursors[1];
      var head = row.slice(0, from.c) + '    ';
      lines[ctx.a] = head + row.slice(to.c);
      ctx.cursors[0] = { l: ctx.a, c: head.length };
      ctx.cursors[1] = { l: ctx.a, c: head.length };
      return { anchors: [] };
    }
    for (i = ctx.a; i <= ctx.b; i += 1) {
      if (BLANK.test(lines[i])) continue;
      if (direction > 0) {
        lines[i] = '    ' + lines[i];
        shiftCursors(ctx.cursors, i, 0, 4);
      } else {
        var cut = lines[i].charAt(0) === '\t' ? 1 : Math.min(4, /^ */.exec(lines[i])[0].length);
        lines[i] = lines[i].slice(cut);
        shiftCursors(ctx.cursors, i, cut, 0);
      }
    }
    return { anchors: [] };
  });
}

// Return at the end of a list item: carry the list on, or end it. Null when
// the line is not a list item (or sits in a fence).
function enterList(text, caret) {
  return listEdit(text, caret, caret, function (ctx) {
    var line = ctx.lines[ctx.a];
    var item = ctx.fenced[ctx.a] ? null : listParts(line);
    if (!item || ctx.cursors[0].c !== line.length) return null;
    if (item.body.trim() === '') {
      if (item.indent > 0) return null;
      ctx.lines[ctx.a] = '';
      ctx.cursors[0] = { l: ctx.a, c: 0 };
      ctx.cursors[1] = { l: ctx.a, c: 0 };
      return { anchors: [] };
    }
    var lead = line.slice(0, item.lead);
    var made = item.kind === 'bullet'
      ? lead + item.marker + item.gap + (item.box ? '[ ] ' : '')
      : lead + (item.number + 1) + item.sep + item.gap;
    ctx.lines.splice(ctx.a + 1, 0, made);
    ctx.fenced.splice(ctx.a + 1, 0, false);
    ctx.cursors[0] = { l: ctx.a + 1, c: made.length };
    ctx.cursors[1] = { l: ctx.a + 1, c: made.length };
    return { anchors: [ctx.a + 1] };
  }) || enterOutdent(text, caret);
}

// True when the line holding the caret sits in a fenced block.
function caretFenced(text, caret) {
  var row = text.slice(0, caret).split('\n').length - 1;
  return fenceMask(text.split('\n'))[row] === true;
}

// Return on an empty nested item moves it out a level.
function enterOutdent(text, caret) {
  if (caretFenced(text, caret)) return null;
  var from = text.lastIndexOf('\n', caret - 1) + 1;
  var to = text.indexOf('\n', caret);
  var line = text.slice(from, to === -1 ? text.length : to);
  var item = listParts(line);
  if (!item || item.indent === 0 || item.body.trim() !== '' || caret !== from + line.length) return null;
  return indentKey(text, caret, caret, -1);
}

// Backspace with the caret just after an item's marker: nested, it outdents;
// at the top level it removes the marker and the task box, keeping the text.
function backspaceList(text, caret) {
  if (caretFenced(text, caret)) return null;
  var from = text.lastIndexOf('\n', caret - 1) + 1;
  var to = text.indexOf('\n', caret);
  var line = text.slice(from, to === -1 ? text.length : to);
  var item = listParts(line);
  if (!item || caret !== from + line.length - item.body.length) return null;
  if (item.indent > 0) return indentKey(text, caret, caret, -1);
  return listEdit(text, caret, caret, function (ctx) {
    if (ctx.fenced[ctx.a]) return null;
    ctx.lines[ctx.a] = item.body;
    ctx.cursors[0] = { l: ctx.a, c: 0 };
    ctx.cursors[1] = { l: ctx.a, c: 0 };
    return { anchors: [ctx.a + 1] };
  });
}

// MARK: - The slash menu
//
// `/` at the start of a line or after a space opens a list of block kinds
// under the caret. What follows the `/` filters it and stays in the text as
// ordinary characters until an item turns the line into that block.
var SLASH_ITEMS = [
  { id: 'text', glyph: 'T', label: 'Text', hint: '', terms: ['text', 'plain', 'paragraph', 'p'] },
  { id: 'h1', glyph: 'H1', label: 'Heading 1', hint: '#', terms: ['heading 1', 'h1', 'title'] },
  { id: 'h2', glyph: 'H2', label: 'Heading 2', hint: '##', terms: ['heading 2', 'h2'] },
  { id: 'h3', glyph: 'H3', label: 'Heading 3', hint: '###', terms: ['heading 3', 'h3'] },
  { id: 'bullet', glyph: '•', label: 'Bullet list', hint: '-', terms: ['bullet list', 'bullet', 'ul', 'list', 'unordered'] },
  { id: 'number', glyph: '1.', label: 'Numbered list', hint: '1.', terms: ['numbered list', 'number', 'ol', 'list', 'ordered'] },
  { id: 'todo', glyph: '☐', label: 'To-do', hint: '[ ]', terms: ['to-do', 'todo', 'task', 'checkbox', 'check', 'checklist'] },
  { id: 'quote', glyph: '“', label: 'Quote', hint: '>', terms: ['quote', 'blockquote', 'cite'] },
  { id: 'code', glyph: '</>', label: 'Code block', hint: '```', terms: ['code block', 'code', 'fence', 'snippet'] },
  { id: 'mermaid', glyph: '◇', label: 'Mermaid diagram', hint: '```mermaid', terms: ['mermaid diagram', 'mermaid', 'diagram', 'chart', 'flowchart'] },
  { id: 'image', glyph: '▣', label: 'Image...', hint: '', terms: ['image', 'picture', 'upload'] },
  { id: 'divider', glyph: '─', label: 'Divider', hint: '---', terms: ['divider', 'hr', 'rule', 'line', 'separator'] }
];
var BLOCK_PREFIX = /^(?:#{1,6} +|[-*+] +(?:\[[ xX]\] +)?|\d+[.)] +|> ?)+/;

function slashMatches(query) {
  var q = query.toLowerCase();
  var first = [];
  var rest = [];
  for (var i = 0; i < SLASH_ITEMS.length; i += 1) {
    var terms = SLASH_ITEMS[i].terms;
    var rank = 2;
    for (var t = 0; t < terms.length; t += 1) {
      var at = terms[t].indexOf(q);
      if (at === 0) rank = 0;
      else if (at > 0 && rank > 1) rank = 1;
    }
    if (rank === 0) first.push(SLASH_ITEMS[i]);
    else if (rank === 1) rest.push(SLASH_ITEMS[i]);
  }
  return first.concat(rest);
}

Live.prototype.menuInput = function (event) {
  if (this.menu) {
    this.menuCheck();
    return;
  }
  if (event.inputType !== 'insertText' || !event.data) return;
  var selection = this.selection();
  if (!selection || selection.start !== selection.end) return;
  // Typed text can arrive in one piece (a fast burst), so `/todo` counts.
  var typed = /^\s*(\/\S*)$/.exec(event.data);
  if (!typed) return;
  var from = selection.end - typed[1].length;
  // A `/` inside a word (a path, a URL, a/b) is just a slash, and so is one in code.
  if (from > 0 && !/\s/.test(this.text.charAt(from - 1))) return;
  if (this.inCode(from)) return;
  this.menuOpen(from);
};

// True when the offset sits in a fenced block or an inline code span, by the
// same line rules `render` draws with.
Live.prototype.inCode = function (offset) {
  var lines = this.text.split('\n');
  var index = this.lineIndex(offset);
  var fenced = false;
  for (var i = 0; i < index; i += 1) {
    if (FENCE.test(lines[i])) fenced = !fenced;
  }
  if (fenced || FENCE.test(lines[index])) return true;
  var column = offset - this.lineBounds(offset).from;
  var line = lines[index];
  var match;
  INLINE.lastIndex = 0;
  while ((match = INLINE.exec(line))) {
    if (match[1] && match.index <= column && column < match.index + match[0].length) return true;
  }
  return false;
};

Live.prototype.menuOpen = function (from) {
  var el = document.createElement('div');
  el.className = 'slash';
  el.id = 'slash-menu';
  el.setAttribute('role', 'listbox');
  el.setAttribute('aria-label', 'Turn this line into');
  var self = this;
  // The mouse must not pull focus, or the editor blur would shut the menu
  // before the click lands.
  el.addEventListener('mousedown', function (e) { e.preventDefault(); });
  el.addEventListener('click', function (e) {
    var row = e.target.closest('[data-index]');
    if (row && self.menu) self.menuApply(self.menu.items[Number(row.getAttribute('data-index'))]);
  });
  el.addEventListener('mousemove', function (e) {
    var row = e.target.closest('[data-index]');
    var at = row ? Number(row.getAttribute('data-index')) : -1;
    if (at >= 0 && self.menu && self.menu.index !== at) {
      self.menu.index = at;
      self.menuDraw();
    }
  });
  document.body.appendChild(el);
  this.menu = { from: from, el: el, items: [], index: 0, missAt: -1, query: null };
  this.root.setAttribute('aria-haspopup', 'listbox');
  this.root.setAttribute('aria-controls', el.id);
  this.root.setAttribute('aria-expanded', 'true');
  this.menuCheck();
};

// The text after the `/` up to the caret filters the list; a caret that has
// left that span, or a `/` that is gone, ends it.
Live.prototype.menuCheck = function () {
  var menu = this.menu;
  if (!menu) return;
  var selection = this.selection();
  if (!selection || selection.start !== selection.end || this.composing) {
    this.menuClose();
    return;
  }
  var caret = selection.end;
  var query = this.text.slice(menu.from + 1, caret);
  if (caret < menu.from + 1 || this.text.charAt(menu.from) !== '/' || query.indexOf('\n') >= 0) {
    this.menuClose();
    return;
  }
  if (query === menu.query) return;
  menu.query = query;
  menu.index = 0;
  menu.items = slashMatches(query);
  if (!menu.items.length) {
    // A space with nothing to match is a sentence, and a couple of strays
    // after the first miss is a typo for nothing.
    if (menu.missAt < 0) menu.missAt = query.length;
    if (/\s$/.test(query) || query.length - menu.missAt >= 2) {
      this.menuClose();
      return;
    }
  } else {
    menu.missAt = -1;
  }
  this.menuDraw();
};

Live.prototype.menuDraw = function () {
  var menu = this.menu;
  var html = '';
  for (var i = 0; i < menu.items.length; i += 1) {
    var item = menu.items[i];
    html += '<div class="slash__item" role="option" id="slash-opt-' + item.id + '" data-index="' +
      i + '" aria-selected="' + (i === menu.index) + '">' +
      '<span class="slash__glyph" aria-hidden="true">' + esc(item.glyph) + '</span>' +
      '<span class="slash__label">' + esc(item.label) + '</span>' +
      '<span class="slash__hint" aria-hidden="true">' + esc(item.hint) + '</span></div>';
  }
  menu.el.innerHTML = html || '<div class="slash__empty">No matching block</div>';
  var current = menu.items[menu.index];
  if (current) {
    this.root.setAttribute('aria-activedescendant', 'slash-opt-' + current.id);
    var row = menu.el.querySelector('[aria-selected="true"]');
    if (row && row.scrollIntoView) row.scrollIntoView({ block: 'nearest' });
  } else {
    this.root.removeAttribute('aria-activedescendant');
  }
  this.menuPlace();
};

// Under the caret; above it when the page ends first.
Live.prototype.menuPlace = function () {
  var menu = this.menu;
  var rect = caretRect();
  if (!rect) return;
  var width = menu.el.offsetWidth;
  var height = menu.el.offsetHeight;
  var left = Math.max(8, Math.min(rect.left, window.innerWidth - width - 8));
  var top = rect.bottom + 6;
  if (top + height > window.innerHeight - 8 && rect.top - height - 6 > 8) top = rect.top - height - 6;
  menu.el.style.left = left + 'px';
  menu.el.style.top = top + 'px';
};

Live.prototype.menuClose = function () {
  var menu = this.menu;
  if (!menu) return;
  this.menu = null;
  if (menu.el.parentNode) menu.el.parentNode.removeChild(menu.el);
  this.root.removeAttribute('aria-expanded');
  this.root.removeAttribute('aria-activedescendant');
  this.root.removeAttribute('aria-controls');
  this.root.removeAttribute('aria-haspopup');
};

// The menu owns the arrows, Enter, Tab and Escape while it is open. True
// when the key was taken.
Live.prototype.menuKey = function (event) {
  var menu = this.menu;
  var key = event.key;
  if (event.metaKey || event.ctrlKey || event.altKey) return false;
  if (key === 'Escape') {
    event.preventDefault();
    this.menuClose();
    return true;
  }
  if (key === 'ArrowDown' || key === 'ArrowUp') {
    if (!menu.items.length) return false;
    event.preventDefault();
    var count = menu.items.length;
    menu.index = (menu.index + (key === 'ArrowDown' ? 1 : count - 1)) % count;
    this.menuDraw();
    return true;
  }
  if (key === 'Enter' || key === 'Tab') {
    if (!menu.items.length) {
      this.menuClose();
      return false;
    }
    event.preventDefault();
    this.menuApply(menu.items[menu.index]);
    return true;
  }
  return false;
};

// The line without its `/query`, and without a block prefix it already had,
// becomes the item's block. One `replace`, so one undo step.
Live.prototype.menuApply = function (item) {
  var menu = this.menu;
  var selection = this.selection();
  this.menuClose();
  if (!menu || !item || !selection) return;
  // A step of its own, so one undo gives back the line as it was typed.
  this.history[this.position].at = 0;
  if (item.id === 'image') {
    this.replace(menu.from, selection.end, '');
    this.history[this.position].at = 0;
    // The file input's change is image_upload.js's, which calls `insert`.
    document.getElementById(this.root.getAttribute('data-live-image')).click();
    return;
  }
  var bounds = this.lineBounds(menu.from);
  var line = this.text.slice(bounds.from, bounds.to);
  var at = menu.from - bounds.from;
  var rest = line.slice(0, at) + line.slice(Math.max(selection.end, menu.from + 1) - bounds.from);
  var indent = /^\s*/.exec(rest)[0];
  rest = rest.slice(indent.length).replace(BLOCK_PREFIX, '').trim();
  var out;
  var caret;
  var id = item.id;
  if (id === 'text') {
    out = rest;
  } else if (id === 'h1' || id === 'h2' || id === 'h3') {
    out = '###'.slice(0, Number(id.charAt(1))) + ' ' + rest;
  } else if (id === 'bullet') {
    out = indent + '- ' + rest;
  } else if (id === 'number') {
    var number = 1;
    if (bounds.from > 0) {
      var above = this.text.slice(this.text.lastIndexOf('\n', bounds.from - 2) + 1, bounds.from - 1);
      var m = NUMBER.exec(above);
      if (m && m[1] === indent) number = Number(m[2]) + 1;
    }
    out = indent + number + '. ' + rest;
  } else if (id === 'todo') {
    out = indent + '- [ ] ' + rest;
  } else if (id === 'quote') {
    out = '> ' + rest;
  } else if (id === 'code' || id === 'mermaid') {
    out = (id === 'mermaid' ? '```mermaid' : '```') + '\n' + rest;
    caret = bounds.from + out.length;
    out += '\n```';
  } else {
    out = (rest ? rest + '\n' : '') + '---\n';
  }
  if (caret === undefined) caret = bounds.from + out.length;
  this.replace(bounds.from, bounds.to, out, caret);
};

// One listener for the page, aimed at the editor now showing.
function activeLive() {
  return lives.find(function (live) { return live.root === document.activeElement; });
}

document.addEventListener('selectionchange', function () {
  var live = activeLive();
  if (live) {
    live.caret = live.selection() || live.caret;
    live.follow();
    live.menuCheck();
  }
});
document.addEventListener('mouseup', function () {
  for (var i = 0; i < lives.length; i += 1) {
    if (lives[i].dragging) {
      lives[i].dragging = false;
      lives[i].follow();
    }
  }
});

// The server renders the textarea, shown, and an empty hidden root beside it.
// With script the two change places, and the line under them says so.
function show(root, store, live) {
  root.hidden = !live;
  store.hidden = live;
  var hints = root.parentNode.querySelectorAll('[data-live-hint]');
  for (var i = 0; i < hints.length; i += 1) hints[i].hidden = (hints[i].getAttribute('data-live-hint') === 'on') !== live;
}

function start(root) {
  var store = document.getElementById(root.getAttribute('data-live-store'));
  // A browser without plaintext editing keeps the plain textarea: some throw
  // on the value, others ignore it.
  try {
    root.contentEditable = 'plaintext-only';
  } catch (error) {
    return;
  }
  if (root.contentEditable !== 'plaintext-only') return;

  root.classList.add('lp');
  root.setAttribute('spellcheck', 'true');
  root.setAttribute('role', 'textbox');
  root.setAttribute('aria-multiline', 'true');
  var desc = document.createElement('span');
  desc.className = 'lp__sr';
  desc.id = store.id + '_description';
  desc.textContent = SLASH_DESCRIPTION;
  root.parentNode.insertBefore(desc, root);
  root.setAttribute('aria-describedby', desc.id);
  root.setAttribute('aria-description', 'Tab indents. Press Escape, then Tab, to leave the editor.');
  show(root, store, true);

  var live = new Live(root, store);
  live.description = desc;
  lives.push(live);
  live.onInsert = function (event) {
    event.preventDefault();
    live.insert(event.detail);
  };
  store.addEventListener('live-editor:insert', live.onInsert);
  live.label = store.labels[0];
  live.onLabel = function (event) {
    event.preventDefault();
    root.focus();
  };
  if (live.label) live.label.addEventListener('click', live.onLabel);
}

// Turbo keeps a copy of a page it leaves, without its listeners: the copy gets
// the plain form back, and `turbo:load` starts a new editor on it.
function stop(live) {
  live.menuClose();
  live.store.removeEventListener('live-editor:insert', live.onInsert);
  if (live.label) live.label.removeEventListener('click', live.onLabel);
  live.description.remove();
  live.root.removeAttribute('contenteditable');
  live.root.removeAttribute('role');
  live.root.classList.remove('lp');
  live.root.textContent = '';
  show(live.root, live.store, false);
}

document.addEventListener('turbo:load', function () {
  document.querySelectorAll('[data-live-store]:not([role])').forEach(start);
});
document.addEventListener('turbo:before-cache', function () {
  lives.forEach(stop);
  lives = [];
});
