// Starts the engine from the page's settings and shows its progress or why it cannot run.
(function () {
  const config = JSON.parse(document.getElementById('engine-config').textContent);
  const threads = document.body.dataset.threads === 'true';
  const overlay = document.getElementById('status');
  const progress = document.getElementById('status-progress');
  const notice = document.getElementById('status-notice');
  // The engine reads this file, beside its main pack, over the project's own settings.
  const SETTINGS_FILE = 'override.cfg';
  let starting = true;

  function show(mode) {
    if (!starting) {
      return;
    }
    overlay.style.visibility = 'visible';
    progress.style.display = mode === 'progress' ? 'block' : 'none';
    notice.style.display = mode === 'notice' ? 'block' : 'none';
  }

  function finish() {
    overlay.remove();
    starting = false;
  }

  function fail(reason) {
    console.error(reason);
    const text = reason instanceof Error ? reason.message : String(reason);
    notice.textContent = text;
    show('notice');
    starting = false;
  }

  function report(current, total) {
    if (current > 0 && total > 0) {
      progress.value = current;
      progress.max = total;
      return;
    }
    progress.removeAttribute('value');
    progress.removeAttribute('max');
  }

  // Lets the content store answer for files already on this device and drop the replaced ones.
  function keepContent() {
    if (!('serviceWorker' in navigator)) {
      return;
    }
    navigator.serviceWorker.register('content_store.js')
      .then(() => navigator.serviceWorker.ready)
      .then((registration) => registration.active.postMessage('tidy'))
      .catch((reason) => console.warn('Content will not be kept on this device:', reason));
  }

  // Puts what the last server picked asks of the engine where the engine looks when it starts.
  function prepare(engine) {
    const settings = window.engineStart ? window.engineStart.file() : '';
    if (settings === '') {
      return Promise.resolve();
    }
    return engine.preloadFile(new TextEncoder().encode(settings).buffer, SETTINGS_FILE);
  }

  const missing = Engine.getMissingFeatures({ threads });
  if (missing.length !== 0) {
    fail('This browser cannot run the game. Missing: ' + missing.join(', '));
    return;
  }
  show('progress');
  keepContent();
  const engine = new Engine(config);
  prepare(engine).then(() => engine.startGame({ onProgress: report })).then(finish, fail);
}());
