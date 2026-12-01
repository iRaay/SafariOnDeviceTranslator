browser.commands?.onCommand.addListener((cmd) => {
  if (cmd === 'toggle-translate') browser.tabs.query({active: true, currentWindow: true}).then(([tab]) => browser.tabs.sendMessage(tab.id, {type: 'doTranslate'}));
});
browser.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (msg.type !== 'translateBatch') return;
  browser.runtime.sendNativeMessage(msg).then(sendResponse).catch(e => sendResponse({ok:false, error:String(e)}));
  return true;
});
