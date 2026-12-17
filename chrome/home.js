document.querySelector("form").addEventListener("submit", event => {
  event.preventDefault();
  const text = document.querySelector("input").value.trim();
  if (text) chrome.search.query({ text });
});
