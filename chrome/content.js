(() => {
  const steps = {
    h: { left: -70 }, j: { top: 70 }, k: { top: -70 }, l: { left: 70 },
    d: { pages: 0.5 }, u: { pages: -0.5 },
  };
  const alphabet = "asdfghjklqwertyuiopzxcvbnm";
  const targets = [
    "a[href]", "button", "input", "textarea", "select", "summary",
    '[role="button"]', '[role="link"]', '[role="textbox"]', '[contenteditable]:not([contenteditable="false"])', "[onclick]",
  ].join(",");

  function scroll(key) {
    const step = steps[key];
    function move(target) {
      if (key === "gg" || key === "G") {
        const scroller = target === window ? document.scrollingElement ?? document.documentElement : target;
        const top = key === "gg" ? 0 : scroller.scrollHeight;
        return target.scrollTo({ top, behavior: "instant" });
      }
      const offset = step.pages
        ? { top: step.pages * (target === window ? innerHeight : target.clientHeight) }
        : step;
      target.scrollBy({ ...offset, behavior: "instant" });
    }

    const axis = step?.left ? "scrollLeft" : "scrollTop";
    const center = document.elementFromPoint(innerWidth / 2, innerHeight / 2);
    for (let el = center; el && el !== document.body; el = el.parentElement) {
      const overflow = getComputedStyle(el)[step?.left ? "overflowX" : "overflowY"];
      if (overflow !== "auto" && overflow !== "scroll") continue;
      const before = el[axis];
      move(el);
      if (before !== el[axis]) return;
    }
    move(window);
  }

  function isAvailable(el) {
    return !el.matches(":disabled, [aria-disabled=true]") &&
      el.checkVisibility({ opacityProperty: true, visibilityProperty: true });
  }

  function visibleRect(el, selector = targets) {
    for (const rect of el.getClientRects()) {
      const left = Math.max(0, rect.left);
      const top = Math.max(0, rect.top);
      const right = Math.min(innerWidth, rect.right);
      const bottom = Math.min(innerHeight, rect.bottom);
      if (left >= right || top >= bottom) continue;
      const hit = document.elementFromPoint((left + right) / 2, (top + bottom) / 2);
      if (hit?.closest(selector) === el) return { left, top, right, bottom };
    }
  }

  const editors = [
    "input:not([type])", "textarea", '[role="textbox"]',
    '[contenteditable]:not([contenteditable="false"])',
    ...["text", "search", "email", "url", "tel", "password", "number"].map(type => `input[type="${type}"]`),
  ].join(",");

  function focusEditor() {
    let fallback;
    for (const el of document.querySelectorAll(editors)) {
      if (el.readOnly || el.closest('[inert], [aria-readonly="true"]') || !isAvailable(el)) continue;
      if (visibleRect(el)) {
        el.focus();
        if (document.activeElement === el) return;
      } else {
        fallback ??= el;
      }
    }
    fallback?.focus();
  }

  let overlay;
  let hints = [];

  function hideHints() {
    if (!overlay) return;
    overlay.remove();
    overlay = null;
    hints = [];
  }

  // Keep the badge attached to its target, preferring space outside other targets.
  function placeBadge(rect, width, placed) {
    const { left, top, right, bottom } = rect;
    const height = 18;
    const x = (left + right - width) / 2;
    const y = (top + bottom - height) / 2;
    const positions = [
      [left - width, y], [x, top - height], [right, y], [x, bottom],
    ];
    let best;
    for (const [px, py] of positions) {
      const left = Math.max(1, Math.min(px, innerWidth - width - 1));
      const top = Math.max(1, Math.min(py, innerHeight - height - 1));
      const right = left + width;
      const bottom = top + height;
      const overlaps = (r, gapX = 0, gapY = 0) => left < r.right + gapX && right > r.left - gapX &&
        top < r.bottom + gapY && bottom > r.top - gapY;
      // Prefer a clear label, then an uncovered target, then space from nearby links.
      let cost = 0;
      if (placed.some(r => overlaps(r, 1, 1))) cost += 4;
      if (overlaps(rect)) cost += 2;
      const [gapX, gapY] = py === y ? [4, 0] : [0, 4];
      if (hints.some(h => h.rect !== rect && overlaps(h.rect, gapX, gapY))) cost += 1;
      if (!best || cost < best.cost) best = { left, top, right, bottom, cost };
      if (!cost) break;
    }
    placed.push(best);
    return best;
  }

  function showHints(mode = "click") {
    const selector = mode === "click" ? targets : "a[href]";
    for (const el of document.querySelectorAll(selector)) {
      if (!isAvailable(el)) continue;
      const rect = visibleRect(el, selector);
      if (!rect) continue;
      if (mode === "click") {
        hints.push({ el, rect });
      } else {
        const href = el.getAttribute("href").trim();
        const url = href && URL.parse(href, el.baseURI);
        if (url && (url.protocol === "http:" || url.protocol === "https:")) {
          hints.push({ rect, url: url.href, active: mode === "foreground" });
        }
      }
    }
    if (!hints.length) return;

    // Replace a short label with its children so no label is a prefix of another.
    const labels = [...alphabet];
    while (labels.length < hints.length) {
      const prefix = labels.shift();
      for (const letter of alphabet) labels.push(prefix + letter);
    }

    overlay = document.createElement("div");
    overlay.setAttribute("aria-hidden", "true");
    overlay.style.cssText = "all:initial;position:fixed;inset:0;z-index:2147483647;pointer-events:none";
    const root = overlay.attachShadow({ mode: "open" });
    const style = document.createElement("style");
    style.textContent = `
      div {
        position: absolute;
        border-radius: 3px;
        outline: 1px solid #b38b404d;
      }
      span {
        position: absolute;
        z-index: 1;
        box-sizing: border-box;
        border: 1px solid #b4a476;
        border-radius: 3px;
        background: #fff1bf;
        color: #332e20;
        font: bold 13px/16px monospace;
        text-align: center;
        text-transform: uppercase;
      }
    `;
    root.append(style);
    const placed = [];
    hints.forEach((hint, index) => {
      hint.label = labels[index];
      const { left, top, right, bottom } = hint.rect;
      const frame = document.createElement("div");
      frame.style.cssText = `left:${left}px;top:${top}px;width:${right - left}px;height:${bottom - top}px`;
      const width = 8 + 8 * hint.label.length;
      const badge = placeBadge(hint.rect, width, placed);
      const span = document.createElement("span");
      span.textContent = hint.label;
      span.style.cssText = `left:${badge.left - left}px;top:${badge.top - top}px;width:${width}px`;
      hint.span = span;
      frame.append(span);
      root.append(frame);
    });
    document.documentElement.append(overlay);
  }

  function selectHint(key) {
    if (key === "Escape") return hideHints();
    hints = hints.filter(hint => {
      if (!hint.label.startsWith(key)) {
        hint.span.parentElement.remove();
        return false;
      }
      hint.label = hint.label.slice(1);
      hint.span.textContent = hint.label;
      return true;
    });
    if (!hints.length) return hideHints();
    const { el, label, url, active } = hints[0];
    if (label) return;
    hideHints();
    if (url) {
      chrome.runtime.sendMessage({ type: "openLink", url, active });
      return;
    }
    el.focus({ preventScroll: true });
    if (el instanceof HTMLElement) el.click();
    else el.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true }));
  }

  const sequences = { "[[": "previousTab", "]]": "nextTab", gg: "top", gf: "background" };
  const brackets = { BracketLeft: "[", BracketRight: "]" };
  let prefix = "";
  let deadline = 0;

  function reset() {
    prefix = "";
    hideHints();
  }

  // The top document owns the setting, including for frames loaded after a toggle.
  const topFrame = window === window.top;
  let shortcutsEnabled = topFrame ? true : undefined;
  let notice;
  let commandBar;

  function showNotice(text) {
    notice?.remove();
    const status = document.createElement("div");
    status.setAttribute("role", "status");
    status.style.cssText = `all:initial;position:fixed;bottom:16px;right:16px;z-index:2147483647;
      pointer-events:none;padding:5px 9px;border-radius:5px;font:12px system-ui;background:#222e;color:white`;
    status.textContent = text;
    document.documentElement.append(status);
    notice = status;
    setTimeout(() => status.remove(), 1200);
  }

  function toggleShortcuts() {
    reset();
    commandBar?.remove();
    commandBar = null;
    shortcutsEnabled = !shortcutsEnabled;
    if (window.length) {
      chrome.runtime.sendMessage({ type: "setShortcuts", enabled: shortcutsEnabled });
    }
    showNotice(shortcutsEnabled ? "단축키 켜짐" : "단축키 꺼짐 · Alt+V");
  }

  const commands = {
    only: "다른 탭 모두 닫기 (고정 탭 포함)",
  };

  function enterCommandMode() {
    if (!shortcutsEnabled || commandBar?.isConnected) return;
    reset();
    const bar = document.createElement("div");
    bar.style.cssText = `all:initial;position:fixed;bottom:16px;left:16px;z-index:2147483647;
      background:#18181b;color:white;border:1px solid #444;border-radius:8px;
      padding:9px 12px;font:16px monospace;box-shadow:0 4px 18px #0005`;
    const input = document.createElement("input");
    input.setAttribute("aria-label", "명령");
    input.autocomplete = "off";
    input.spellcheck = false;
    input.style.cssText = "all:unset;width:min(32ch,70vw);cursor:text";
    const hint = document.createElement("div");
    hint.setAttribute("role", "status");
    hint.style.cssText = `color:#b9c3d5;font:13px system-ui;max-width:72vw;
      padding-bottom:7px;margin-bottom:7px;border-bottom:1px solid #38383e`;
    bar.attachShadow({ mode: "closed" }).append(hint, ":", input);
    let match;
    function updateHint() {
      const prefix = input.value.trimStart();
      match = Object.keys(commands).find(name => name.startsWith(prefix));
      hint.hidden = !match;
      if (match) {
        const key = prefix === match ? "Enter" : "Tab";
        hint.textContent = `${key}  ·  :${match}  ·  ${commands[match]}`;
      }
    }
    input.addEventListener("input", updateHint);
    updateHint();
    commandBar = bar;
    input.addEventListener("blur", () => {
      bar.remove();
      commandBar = null;
    });
    input.addEventListener("keydown", event => {
      event.stopPropagation();
      if (!event.isTrusted || event.isComposing) return;
      if (event.key === "Tab" && !event.ctrlKey && !event.altKey && !event.metaKey) {
        event.preventDefault();
        if (match) {
          input.value = match;
          updateHint();
        }
      } else if (event.key === "Escape" || (event.key === "Backspace" && !input.value)) {
        event.preventDefault();
        input.blur();
      } else if (event.key === "Enter") {
        event.preventDefault();
        const command = input.value.trim();
        input.blur();
        if (Object.hasOwn(commands, command)) {
          chrome.runtime.sendMessage(command).then(ok => {
            if (!ok) showNotice("다른 탭을 닫지 못했습니다");
          });
        } else if (command) {
          showNotice("알 수 없는 명령");
        }
      }
    });
    document.documentElement.append(bar);
    input.focus({ preventScroll: true });
  }

  chrome.runtime.onMessage.addListener((message, _, respond) => {
    if (topFrame) {
      if (message === "commandMode") enterCommandMode();
      if (message === "toggleShortcuts") toggleShortcuts();
      if (message === "getShortcuts" || message === "toggleShortcuts") respond(shortcutsEnabled);
    } else if (message?.type === "setShortcuts") {
      reset();
      shortcutsEnabled = message.enabled;
    }
  });
  if (!topFrame) {
    chrome.runtime.sendMessage("getShortcuts").then(enabled => {
      shortcutsEnabled ??= enabled ?? true;
    });
  }

  window.addEventListener("keydown", event => {
    if (!chrome.runtime?.id) return;
    if (event.code === "KeyV" && event.altKey && !event.shiftKey && !event.ctrlKey &&
        !event.metaKey && !event.defaultPrevented && !event.isComposing) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (event.repeat) return;
      if (topFrame) toggleShortcuts();
      else chrome.runtime.sendMessage("toggleShortcuts");
      return;
    }
    if (!shortcutsEnabled || event.target === commandBar) return;
    if (["Shift", "Control", "Alt", "Meta"].includes(event.key)) return;
    if (event.defaultPrevented || event.isComposing || event.ctrlKey ||
        event.metaKey || event.altKey) return reset();
    const target = event.composedPath()[0];
    if (!(target instanceof Element)) return;
    if (target.isContentEditable || target.closest('input, textarea, select, [role="textbox"]')) {
      reset();
      if (!event.shiftKey && event.key === "Escape") target.blur();
      return;
    }

    if (event.isTrusted && event.key === ":") {
      event.preventDefault();
      event.stopImmediatePropagation();
      reset();
      if (topFrame) enterCommandMode();
      else chrome.runtime.sendMessage("commandMode");
      return;
    }

    // Use physical keys so switching to a Korean keyboard keeps the same bindings.
    const key = /^Key[A-Z]$/.test(event.code) ? event.code[3].toLowerCase() : brackets[event.code] ?? event.key;
    if (event.shiftKey && !overlay) {
      reset();
      if (!["f", "g", "h", "l"].includes(key)) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      if (event.repeat) return;
      if (key === "f") return showHints("foreground");
      if (key === "g") return scroll("G");
      chrome.runtime.sendMessage(key === "h" ? "back" : "forward");
      return;
    }
    const command = prefix && event.timeStamp <= deadline && sequences[prefix + key];
    const isPrefix = key === "g" || key === "[" || key === "]";
    if (!event.repeat) prefix = "";
    if (overlay && key !== "Escape" && !alphabet.includes(key)) return hideHints();
    if (!overlay && !command && !isPrefix && !Object.hasOwn(steps, key) && key !== "f" && key !== "i") return;

    event.preventDefault();
    event.stopImmediatePropagation();
    if (overlay) {
      if (!event.repeat) selectHint(key);
    } else if (Object.hasOwn(steps, key)) {
      scroll(key);
    } else if (event.repeat) {
      return;
    } else if (command === "top") {
      scroll("gg");
    } else if (command === "background") {
      showHints("background");
    } else if (command) {
      chrome.runtime.sendMessage(command);
    } else if (isPrefix) {
      prefix = key;
      deadline = event.timeStamp + 2000;
    } else if (key === "f") {
      showHints();
    } else if (key === "i") {
      focusEditor();
    }
  }, true);

  window.addEventListener("scroll", hideHints, true);
  window.addEventListener("resize", hideHints);
  window.addEventListener("blur", reset);
  window.addEventListener("pointerdown", reset, true);
})();
