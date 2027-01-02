document.documentElement.lang = "zh-CN";
document.documentElement.dataset.language = "zh";

Shiny.addCustomMessageHandler("workbench-language", (language) => {
  document.documentElement.lang = language === "en" ? "en" : "zh-CN";
  document.documentElement.dataset.language = language;
});

Shiny.addCustomMessageHandler("workbench-stage", (stage) => {
  document.querySelectorAll(".step-button").forEach((button) => {
    if (button.dataset.stage === stage) {
      button.setAttribute("aria-current", "step");
    } else {
      button.removeAttribute("aria-current");
    }
  });
});
