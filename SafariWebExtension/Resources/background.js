const api = globalThis.browser ?? globalThis.chrome;
api.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (msg.type === 'startTranslation' || msg.type === 'pollResult') {
    api.runtime.sendNativeMessage(msg).then(sendResponse).catch(e => sendResponse(msg.type === 'pollResult' ? {done:false,error:String(e)} : {mode:'error',error:String(e)}));
    return true;
  }
});
