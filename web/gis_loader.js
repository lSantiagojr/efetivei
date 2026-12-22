(() => {
  // google_sign_in_web 1.1.3 injeta GIS durante o registro automático.
  // Retém somente esse script até a sessão ou uma ação solicitar o Drive.
  const head = document.head;
  const append = head.appendChild;
  let deferredScript;
  let loading;
  let ready = false;
  let onReady;
  head.appendChild = function (node) {
    if (node.tagName === 'SCRIPT' && node.src === 'https://accounts.google.com/gsi/client') {
      deferredScript = node;
      head.appendChild = append;
      const notifyPlugin = window.onGoogleLibraryLoad;
      window.onGoogleLibraryLoad = () => {
        if (ready) return;
        notifyPlugin();
        ready = true;
        onReady?.();
      };
      return node;
    }
    return append.call(this, node);
  };

  window.loadEfetiveiGoogle = () => {
    if (ready) return Promise.resolve();
    if (loading) return loading;
    if (!deferredScript) return Promise.reject(new Error('GIS script unavailable'));
    const script = deferredScript.cloneNode();
    loading = new Promise((resolve, reject) => {
      let settled = false;
      const timer = setTimeout(() => fail(), 10000);
      function fail() {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        onReady = null;
        script.remove();
        reject(new Error('GIS load failed'));
      }
      script.addEventListener('error', fail, {once: true});
      onReady = () => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        onReady = null;
        resolve();
      };
      append.call(head, script);
    }).catch(error => {
      loading = null;
      throw error;
    });
    return loading;
  };
})();
