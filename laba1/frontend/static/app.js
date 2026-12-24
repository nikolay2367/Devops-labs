const form = document.querySelector("#note-form");
const input = document.querySelector("#content");
const list = document.querySelector("#notes");
const empty = document.querySelector("#empty");
const count = document.querySelector("#count");
const message = document.querySelector("#message");

function formatDate(value) {
  return new Date(value).toLocaleString("ru-RU", {
    dateStyle: "medium", timeStyle: "short"
  });
}

async function loadNotes() {
  const response = await fetch("/api/notes");
  if (!response.ok) throw new Error("Не удалось загрузить заметки.");
  const notes = await response.json();
  list.replaceChildren();
  count.textContent = notes.length;
  empty.hidden = notes.length > 0;

  for (const note of notes) {
    const item = document.createElement("li");
    item.className = "note";
    const text = document.createElement("p");
    text.textContent = note.content;
    const time = document.createElement("time");
    time.dateTime = note.created_at;
    time.textContent = formatDate(note.created_at);
    item.append(text, time);
    list.append(item);
  }
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  message.textContent = "";
  const content = input.value.trim();
  if (!content) return;

  try {
    const response = await fetch("/api/notes", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ content })
    });
    const result = await response.json();
    if (!response.ok) throw new Error(result.error || "Ошибка сохранения.");
    input.value = "";
    await loadNotes();
    message.style.color = "#27845f";
    message.textContent = "Заметка сохранена в PostgreSQL.";
  } catch (error) {
    message.style.color = "#b04444";
    message.textContent = error.message;
  }
});

loadNotes().catch((error) => {
  message.textContent = error.message;
});
