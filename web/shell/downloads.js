// Gives the game window.pageDownloads.begin(address), as Godot reads only one small piece a frame.
(function () {
  function joined(pieces, length) {
    const whole = new Uint8Array(length);
    let at = 0;
    for (const piece of pieces) {
      whole.set(piece, at);
      at += piece.length;
    }
    return whole.buffer;
  }

  async function collect(file, address) {
    const reply = await fetch(address);
    if (reply.status !== 200) {
      return;
    }
    const pieces = [];
    const reader = reply.body.getReader();
    for (let next = await reader.read(); !next.done; next = await reader.read()) {
      pieces.push(next.value);
      file.received += next.value.length;
    }
    file.bytes = joined(pieces, file.received);
  }

  // The game watches the returned file: once settled, bytes is the whole of it, or null.
  window.pageDownloads = {
    begin: function (address) {
      const file = { received: 0, bytes: null, settled: false };
      collect(file, address).catch(() => {}).then(() => {
        file.settled = true;
      });
      return file;
    },
  };
}());
