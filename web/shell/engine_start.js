// Starts the engine with what the server last picked asks of it: window.engineStart.
(function () {
  const KEPT = 'engine_start';
  const HEADING = 'engine_heading';
  // As "engine" in the contract lists them: the Godot project setting each name stands for,
  // the engine's own value and the most a server may ask for.
  const SETTINGS = {
    lights_per_object: ['rendering/limits/opengl/max_lights_per_object', 8, 64],
    renderable_lights: ['rendering/limits/opengl/max_renderable_lights', 32, 128],
  };

  function kept() {
    try {
      return JSON.parse(localStorage.getItem(KEPT));
    } catch (reason) {
      return null;
    }
  }

  // A line for each name above that is asked a whole number over the engine's own value and
  // within its range. Anything else is passed over.
  function fileFor(asked) {
    let text = '';
    for (const [name, [setting, own, most]] of Object.entries(SETTINGS)) {
      const value = asked !== null && typeof asked === 'object' ? asked[name] : undefined;
      if (Number.isInteger(value) && value > own && value <= most) {
        const cut = setting.indexOf('/');
        text += `[${setting.slice(0, cut)}]\n\n${setting.slice(cut + 1)}=${value}\n\n`;
      }
    }
    return text;
  }

  window.engineStart = {
    // The settings file to start the engine with; empty for the engine as it is.
    file: function () {
      return fileFor(kept());
    },

    // Keeps what a server asks, given as JSON, and loads the page again; heading() then gives
    // the game its own note of that server. False when the browser keeps nothing: the page stays.
    restart: function (asked, heading) {
      try {
        localStorage.setItem(KEPT, asked);
        sessionStorage.setItem(HEADING, heading);
      } catch (reason) {
        return false;
      }
      window.location.reload();
      return true;
    },

    // The game's note of the server the page was loaded again for, once; null otherwise.
    heading: function () {
      try {
        const heading = sessionStorage.getItem(HEADING);
        sessionStorage.removeItem(HEADING);
        return heading;
      } catch (reason) {
        return null;
      }
    },
  };
}());
