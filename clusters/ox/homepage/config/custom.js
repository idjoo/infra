// Keep the full dashboard available if the script or header fails to load.
(() => {
  const mount = () => {
    const header = document.querySelector("#widgets-wrap");
    if (!header || !header.querySelector(".information-widget-search")) return false;
    if (header.querySelector("#mobile-details")) return true;
    const toggle = document.createElement("button");
    toggle.id = "mobile-details";
    toggle.type = "button";
    toggle.textContent = "Details";
    toggle.setAttribute("aria-pressed", "false");
    toggle.onclick = () => {
      toggle.setAttribute("aria-pressed", String(toggle.getAttribute("aria-pressed") !== "true"));
    };
    header.append(toggle);
    return true;
  };
  if (!mount()) {
    const observer = new MutationObserver(() => {
      if (mount()) observer.disconnect();
    });
    observer.observe(document.documentElement, { childList: true, subtree: true });
  }
})();
