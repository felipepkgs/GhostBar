const bars = document.querySelectorAll(".bar");

// Rebuilds the Control Strip row from the user's real, live customization —
// pushed from Swift (ControlStripReader) right before each fade-in.
window.setControlStrip = function (items) {
  const bar = document.getElementById("barControl");
  const dot = bar.querySelector(".dot");
  bar.querySelectorAll(".group, .spacer").forEach((el) => el.remove());

  items.forEach((item) => {
    if (item.kind === "space") {
      const spacer = document.createElement("div");
      spacer.className = "spacer";
      bar.insertBefore(spacer, dot);
      return;
    }
    const group = document.createElement("div");
    group.className = "group";
    group.style.flex = String(item.icons.length);
    item.icons.forEach((icon) => {
      const seg = document.createElement("div");
      seg.className = "seg";
      if (icon.type === "image" || icon.type === "image-small") {
        const img = document.createElement("img");
        img.className = icon.type === "image-small" ? "icon-img small" : "icon-img";
        img.src = "icons/" + icon.value;
        seg.appendChild(img);
      } else {
        seg.textContent = icon.value;
      }
      group.appendChild(seg);
    });
    bar.insertBefore(group, dot);
  });
};

// Hides whichever row ISN'T the Touch Bar's actual current mode for the
// frontmost app, instead of always presenting both as equally plausible.
window.setMode = function (mode) {
  const fKeysRow = document.getElementById("barFKeys").closest(".row");
  const controlRow = document.getElementById("barControl").closest(".row");
  fKeysRow.classList.toggle("hidden", mode !== "functionKeys");
  controlRow.classList.toggle("hidden", mode !== "controlStrip");
};

let wasTouchActive = false;

window.onTouchPosition = function (data) {
  const active = !!(data && data.active);
  const justTouchedDown = active && !wasTouchActive;
  wasTouchActive = active;

  bars.forEach((bar) => {
    const dot = bar.querySelector(".dot");
    if (!active) {
      dot.style.opacity = "0";
      clearActiveSeg(bar);
      return;
    }
    dot.style.opacity = "1";
    dot.style.left = (data.x * 100) + "%";
    const matchedSeg = highlightSeg(bar, data.x);
    if (justTouchedDown && matchedSeg) {
      matchedSeg.classList.remove("glass-press");
      void matchedSeg.offsetWidth;
      matchedSeg.classList.add("glass-press");
    }
    if (!bar.closest(".row.hidden") && matchedSeg) {
      const icon = matchedSeg.querySelector(".icon-img");
      const source = icon && icon.getAttribute("src").split("/").pop().replace(/\.png$/, "");
      const groupIndex = [...matchedSeg.parentElement.children].indexOf(matchedSeg);
      const names = {
        brightness: ["Brightness Down", "Brightness Up"],
        "keyboard-brightness": ["Keyboard Brightness Down", "Keyboard Brightness Up"],
        "volume-mute": ["Mute"],
        "volume-down": ["Volume Down"],
        "volume-up": ["Volume Up"],
      };
      const name = source ? (names[source]?.[groupIndex] || source.replace(/-/g, " ")) : matchedSeg.textContent;
      const hint = document.getElementById("action");
      hint.textContent = name;
      hint.classList.add("visible");
    }
  });
  if (!active) document.getElementById("action").classList.remove("visible");
};

function highlightSeg(bar, fraction) {
  const rect = bar.getBoundingClientRect();
  const pointerX = rect.left + fraction * rect.width;
  let match = null;
  bar.querySelectorAll(".seg").forEach((seg) => {
    const segRect = seg.getBoundingClientRect();
    if (pointerX >= segRect.left && pointerX <= segRect.right) match = seg;
  });
  bar.querySelectorAll(".seg.active-seg").forEach((seg) => {
    if (seg !== match) seg.classList.remove("active-seg");
  });
  if (match) match.classList.add("active-seg");
  return match;
}

// Answers "is this touch position over Volume Up/Down/Mute" — those have
// their own system sound when pressed, so Swift's touch-sound feature (see
// OverlayPanelController.maybeScheduleTouchSound) skips playing on top of
// it. Deterministic instead of guessing from event timing (tried that
// three times, on the Swift side, racing sendAction's arrival against a
// fixed delay — never reliably worked, since it depends on how long the OS
// itself takes to report the action back, which varies). This runs the
// exact same hit-test highlightSeg already uses for the visible highlight,
// against whichever row is actually showing, then checks the matched
// segment's own icon filename — volume-up.png/volume-down.png/
// volume-mute.png all contain "volume".
window.isTouchOverOwnSoundControl = function (fraction) {
  const activeBar = document.querySelector(".row:not(.hidden) .bar");
  if (!activeBar) return false;
  const rect = activeBar.getBoundingClientRect();
  const pointerX = rect.left + fraction * rect.width;
  let match = null;
  activeBar.querySelectorAll(".seg").forEach((seg) => {
    const segRect = seg.getBoundingClientRect();
    if (pointerX >= segRect.left && pointerX <= segRect.right) match = seg;
  });
  const img = match && match.querySelector(".icon-img");
  return !!(img && /volume/i.test(img.getAttribute("src") || ""));
};

function clearActiveSeg(bar) {
  bar.querySelectorAll(".seg.active-seg").forEach((seg) => seg.classList.remove("active-seg"));
}

let actionHideTimer = null;

window.onAction = function (label) {
  const el = document.getElementById("action");
  el.textContent = label;
  el.classList.add("visible");
  clearTimeout(actionHideTimer);
  actionHideTimer = setTimeout(() => el.classList.remove("visible"), 2000);
};
