'use strict';

/**
 * UWAISNOTE MV3 Service Worker
 * Zero-idle-RAM design: sleeps until the user clicks the toolbar icon or
 * presses Alt+N, then injects the overlay scripts only into the active tab.
 */

function isInjectableUrl(url) {
  if (!url) return false;
  if (
    url.startsWith('chrome://') ||
    url.startsWith('chrome-extension://') ||
    url.startsWith('edge://') ||
    url.startsWith('about:') ||
    url.startsWith('devtools://') ||
    url.startsWith('https://chromewebstore.google.com/') ||
    url.startsWith('https://chrome.google.com/webstore')
  ) {
    return false;
  }
  return url.startsWith('http://') || url.startsWith('https://') || url.startsWith('file://');
}

async function openFallbackPopup(tabId) {
  try {
    await chrome.action.setPopup({ tabId, popup: 'popup.html' });
    await chrome.action.openPopup();
  } catch {
    // Some browser states disallow programmatic openPopup; keep popup set for next click.
  }
}

async function toggleOverlayInTab(tab) {
  if (!tab || typeof tab.id !== 'number') return;

  if (!isInjectableUrl(tab.url)) {
    await openFallbackPopup(tab.id);
    return;
  }

  // Ensure popup is cleared on normal pages so clicking the icon toggles the overlay.
  await chrome.action.setPopup({ tabId: tab.id, popup: '' }).catch(() => {});

  try {
    const res = await chrome.tabs.sendMessage(tab.id, { type: 'UWAISNOTE_TOGGLE' });
    if (res && res.ok) return;
  } catch {
    // Content script is not yet injected in this tab; inject on demand below.
  }

  try {
    await chrome.scripting.executeScript({
      target: { tabId: tab.id },
      files: ['engine_bridge.js', 'notepad.js', 'content_overlay.js'],
    });
    await chrome.tabs.sendMessage(tab.id, { type: 'UWAISNOTE_SHOW' });
  } catch {
    // Restricted frame/page fallback
    await openFallbackPopup(tab.id);
  }
}

chrome.action.onClicked.addListener((tab) => {
  void toggleOverlayInTab(tab);
});

chrome.commands.onCommand.addListener(async (command) => {
  if (command !== 'toggle-overlay') return;
  const [tab] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
  await toggleOverlayInTab(tab);
});
