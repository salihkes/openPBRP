// Starts the engine from the page's settings and shows its progress or why it cannot run.
(function () {
  const config = JSON.parse(document.getElementById('engine-config').textContent);
  const threads = document.body.dataset.threads === 'true';
  const overlay = document.getElementById('status');
  const progress = document.getElementById('status-progress');
  const notice = document.getElementById('status-notice');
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

  const missing = Engine.getMissingFeatures({ threads });
  if (missing.length !== 0) {
    fail('This browser cannot run the game. Missing: ' + missing.join(', '));
    return;
  }
  show('progress');
  new Engine(config).startGame({ onProgress: report }).then(finish, fail);
}());
