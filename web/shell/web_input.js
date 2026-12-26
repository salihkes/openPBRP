// Bridges browser paste, virtual-keyboard dismissal and HTML account forms with the canvas.
(function () {
  const canvas = document.getElementById('canvas');
  const callbacks = { onPaste: null, onBlur: null };
  let pasteSink = null;
  let formClip = null;
  let formNode = null;
  let formFields = {};
  let lastLayout = null;
  let fromGodot = false;
  let inSubmit = false;
  let ignoreBlur = false;

  function ensurePasteSink() {
    if (pasteSink) {
      return pasteSink;
    }
    pasteSink = document.createElement('textarea');
    pasteSink.className = 'web-paste-sink';
    pasteSink.tabIndex = -1;
    pasteSink.setAttribute('aria-hidden', 'true');
    document.body.appendChild(pasteSink);
    return pasteSink;
  }

  function isFormField(el) {
    return !!(formClip && el && formClip.contains(el));
  }

  function isGodotVk(el) {
    if (!el || el === pasteSink || isFormField(el)) {
      return false;
    }
    return (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA') && el.style.zIndex === '-1';
  }

  function isIme(el) {
    return !!(el && el.classList && el.classList.contains('ime'));
  }

  function isPasteShortcut(evt) {
    const key = (evt.key || '').toLowerCase();
    if ((evt.ctrlKey || evt.metaKey) && !evt.altKey && (evt.code === 'KeyV' || key === 'v')) {
      return true;
    }
    return evt.shiftKey && !evt.ctrlKey && !evt.metaKey && !evt.altKey && evt.code === 'Insert';
  }

  function restoreCanvas() {
    if (document.activeElement === pasteSink && canvas) {
      pasteSink.value = '';
      canvas.focus();
    }
  }

  function onKeyDown(evt) {
    if (isFormField(evt.target)) {
      return;
    }
    if (isGodotVk(evt.target) && evt.key === 'Escape') {
      evt.preventDefault();
      evt.stopImmediatePropagation();
      ignoreBlur = true;
      evt.target.blur();
      ignoreBlur = false;
      if (canvas) {
        canvas.focus();
      }
      if (callbacks.onBlur) {
        callbacks.onBlur();
      }
      return;
    }
    if (!isPasteShortcut(evt)) {
      return;
    }
    if (evt.target !== canvas && !isIme(evt.target)) {
      return;
    }
    evt.stopImmediatePropagation();
    if (evt.target === canvas) {
      const sink = ensurePasteSink();
      sink.value = '';
      sink.focus();
      window.setTimeout(restoreCanvas, 0);
    }
  }

  function onPaste(evt) {
    if (isFormField(evt.target) || isGodotVk(evt.target)) {
      return;
    }
    const text = evt.clipboardData ? evt.clipboardData.getData('text/plain') : '';
    evt.preventDefault();
    evt.stopImmediatePropagation();
    if (isIme(evt.target)) {
      evt.target.innerHTML = '';
    }
    restoreCanvas();
    if (text && callbacks.onPaste) {
      callbacks.onPaste(text);
    }
  }

  function onBlur(evt) {
    if (ignoreBlur || !isGodotVk(evt.target)) {
      return;
    }
    window.setTimeout(function () {
      const active = document.activeElement;
      if (!isGodotVk(active) && !isFormField(active) && callbacks.onBlur) {
        callbacks.onBlur();
      }
    }, 0);
  }

  function forwardWheel(evt) {
    if (!canvas) {
      return;
    }
    canvas.dispatchEvent(new WheelEvent('wheel', {
      deltaX: evt.deltaX,
      deltaY: evt.deltaY,
      deltaMode: evt.deltaMode,
      clientX: evt.clientX,
      clientY: evt.clientY,
      bubbles: true,
      cancelable: true,
    }));
  }

  function makeField(item, onChange, onCancel) {
    const input = document.createElement('input');
    input.className = 'web-form-field';
    input.type = item.type === 'password' ? 'password' : 'text';
    input.name = item.autocomplete === 'username' ? 'username' : item.key;
    input.autocomplete = item.autocomplete || 'off';
    input.maxLength = item.maxLength || 128;
    input.value = item.value || '';
    input.spellcheck = false;
    input.autocapitalize = 'none';
    input.setAttribute('autocorrect', 'off');
    const sync = function () {
      if (onChange) {
        onChange(item.key, input.value);
      }
    };
    input.addEventListener('input', sync);
    input.addEventListener('change', sync);
    input.addEventListener('wheel', forwardWheel, { passive: true });
    input.addEventListener('keydown', function (evt) {
      if (evt.key === 'Escape' && onCancel) {
        evt.preventDefault();
        input.blur();
        if (canvas) {
          canvas.focus();
        }
        onCancel();
      }
    });
    return input;
  }

  function addHiddenUsername(form, username) {
    if (!username) {
      return;
    }
    const hidden = document.createElement('input');
    hidden.className = 'web-form-hidden';
    hidden.type = 'text';
    hidden.name = 'username';
    hidden.autocomplete = 'username';
    hidden.readOnly = true;
    hidden.tabIndex = -1;
    hidden.setAttribute('aria-hidden', 'true');
    hidden.value = username;
    form.appendChild(hidden);
  }

  function addHiddenSubmit(form) {
    const submit = document.createElement('button');
    submit.className = 'web-form-hidden';
    submit.type = 'submit';
    submit.tabIndex = -1;
    submit.setAttribute('aria-hidden', 'true');
    form.appendChild(submit);
  }

  function unmountForm() {
    if (!formClip) {
      return;
    }
    const hadFocus = isFormField(document.activeElement);
    formClip.remove();
    formClip = null;
    formNode = null;
    formFields = {};
    lastLayout = null;
    if (hadFocus && canvas) {
      canvas.focus();
    }
  }

  function mountForm(specJson, onChange, onSubmit, onCancel) {
    unmountForm();
    const spec = JSON.parse(specJson);
    formClip = document.createElement('div');
    formClip.className = 'web-form-clip';
    formNode = document.createElement('form');
    formNode.className = 'web-form';
    formNode.method = 'post';
    formNode.action = window.location.pathname;
    formNode.noValidate = true;
    formNode.dataset.formId = spec.id || '';
    addHiddenUsername(formNode, spec.username || '');
    for (const item of spec.fields || []) {
      const input = makeField(item, onChange, onCancel);
      formFields[item.key] = input;
      formNode.appendChild(input);
    }
    addHiddenSubmit(formNode);
    formNode.addEventListener('submit', function (evt) {
      evt.preventDefault();
      if (fromGodot || !onSubmit) {
        return;
      }
      inSubmit = true;
      try {
        onSubmit();
      } finally {
        inSubmit = false;
      }
    });
    formClip.appendChild(formNode);
    document.body.appendChild(formClip);
  }

  function applyLayout(layout) {
    if (!formClip || !canvas || !layout) {
      return;
    }
    const rect = canvas.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) {
      return;
    }
    const sx = rect.width / layout.view[0];
    const sy = rect.height / layout.view[1];
    const scale = Math.min(sx, sy);
    const clip = layout.clip;
    if (clip[2] <= 0 || clip[3] <= 0) {
      formClip.style.visibility = 'hidden';
      return;
    }
    formClip.style.left = `${rect.left + clip[0] * sx}px`;
    formClip.style.top = `${rect.top + clip[1] * sy}px`;
    formClip.style.width = `${clip[2] * sx}px`;
    formClip.style.height = `${clip[3] * sy}px`;
    formClip.style.visibility = 'visible';
    for (const key of Object.keys(formFields)) {
      const box = layout.fields[key];
      const input = formFields[key];
      if (!box) {
        continue;
      }
      input.style.left = `${(box[0] - clip[0]) * sx}px`;
      input.style.top = `${(box[1] - clip[1]) * sy}px`;
      input.style.width = `${box[2] * sx}px`;
      input.style.height = `${box[3] * sy}px`;
      input.style.fontSize = `${17 * scale}px`;
      input.style.borderRadius = `${18 * scale}px`;
      input.style.borderWidth = `${Math.max(1, 2 * scale)}px`;
      input.style.padding = `0 ${14 * scale}px`;
    }
  }

  function layoutForm(layoutJson) {
    lastLayout = JSON.parse(layoutJson);
    applyLayout(lastLayout);
  }

  function relayout() {
    applyLayout(lastLayout);
  }

  function readForm() {
    const values = {};
    for (const key of Object.keys(formFields)) {
      values[key] = formFields[key].value;
    }
    return JSON.stringify(values);
  }

  function setFieldValue(key, value) {
    if (formFields[key] && formFields[key].value !== value) {
      formFields[key].value = value;
    }
  }

  function setBusy(busy) {
    for (const key of Object.keys(formFields)) {
      formFields[key].disabled = !!busy;
    }
  }

  function notifySubmit() {
    if (!formNode || inSubmit) {
      return;
    }
    fromGodot = true;
    try {
      if (formNode.requestSubmit) {
        formNode.requestSubmit();
      } else {
        formNode.dispatchEvent(new Event('submit', { cancelable: true }));
      }
    } finally {
      fromGodot = false;
    }
  }

  window.addEventListener('keydown', onKeyDown, true);
  window.addEventListener('paste', onPaste, true);
  window.addEventListener('blur', onBlur, true);
  window.addEventListener('resize', relayout);
  if (window.visualViewport) {
    window.visualViewport.addEventListener('resize', relayout);
  }

  window.webInput = {
    setCallbacks: function (onPasteCb, onBlurCb) {
      callbacks.onPaste = onPasteCb;
      callbacks.onBlur = onBlurCb;
    },
    mountForm: mountForm,
    layoutForm: layoutForm,
    readForm: readForm,
    setFieldValue: setFieldValue,
    setBusy: setBusy,
    notifySubmit: notifySubmit,
    unmountForm: unmountForm,
  };
}());
