'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const container = document.getElementById('app');
  if (!container || !window.UwaisNotepad) return;
  const api = window.UwaisNotepad.mount(container, {
    mode: 'popup',
    onRequestHide: () => window.close(),
  });
  await api.ready;
  api.focusEditor();
});
