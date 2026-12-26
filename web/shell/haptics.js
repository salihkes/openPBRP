
// Gives the game window.xrHaptics.pulse(hand, strength, milliseconds), which WebXR in Godot lacks.
(function () {
  if (!navigator.xr) {
    return;
  }
  const request = navigator.xr.requestSession.bind(navigator.xr);
  let session = null;
  navigator.xr.requestSession = async function (mode, init) {
    session = await request(mode, init);
    session.addEventListener('end', function () {
      session = null;
    });
    return session;
  };
  window.xrHaptics = {
    pulses: 0,
    pulse: function (hand, strength, milliseconds) {
      this.pulses += 1;
      if (session === null) {
        return;
      }
      for (const source of session.inputSources) {
        const actuators = source.gamepad && source.gamepad.hapticActuators;
        if (source.handedness === hand && actuators && actuators[0] && actuators[0].pulse) {
          actuators[0].pulse(strength, milliseconds);
        }
      }
    },
  };
}());
