/* SPDX-License-Identifier: MIT */
/* ==========================================================================
 * zsh-macos-apps interactive showcase engine
 * Zero external dependencies, zero network calls, 1:1 with macos-apps.zsh v1.0.0.
 * ========================================================================== */

(function () {
  "use strict";

  var VERSION = "1.0.0";

  /* ------------------------------------------------------------------------
   * Phosphor Polarity Modes (1bpp Minimal Workstation)
   * ------------------------------------------------------------------------ */
  var PHOSPHOR_MODES = {
    white: "MODE: WHITE (#000000 / #ffffff) \u00b7 21.0:1",
    amber: "MODE: AMBER (#0a0806 / #ffb000) \u00b7 11.4:1",
    green: "MODE: GREEN (#070a07 / #33ff6a) \u00b7 14.8:1",
    paper: "MODE: PAPER (#ffffff / #000000) \u00b7 21.0:1",
  };

  var PHOSPHOR_THEME_COLORS = {
    white: "#000000",
    amber: "#0a0806",
    green: "#070a07",
    paper: "#ffffff",
  };

  /* ------------------------------------------------------------------------
   * Simulated macOS Application Catalog (Zero PII / Generic Upstream Apps)
   * ------------------------------------------------------------------------ */
  var DEFAULT_APPS = [
    { slug: "safari", name: "Safari", path: "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app", http: true, cryptex: true },
    { slug: "finder", name: "Finder", path: "/System/Library/CoreServices/Finder.app", http: false },
    { slug: "preview", name: "Preview", path: "/System/Applications/Preview.app", http: false },
    { slug: "textedit", name: "TextEdit", path: "/System/Applications/TextEdit.app", http: false },
    { slug: "system-settings", name: "System Settings", path: "/System/Applications/System Settings.app", http: false, compact: "systemsettings", crossVer: ["system-preferences", "systempreferences"] },
    { slug: "activity-monitor", name: "Activity Monitor", path: "/System/Applications/Utilities/Activity Monitor.app", http: false, compact: "activitymonitor" },
    { slug: "calculator", name: "Calculator", path: "/System/Applications/Calculator.app", http: false },
    { slug: "calendar", name: "Calendar", path: "/System/Applications/Calendar.app", http: false },
    { slug: "mail", name: "Mail", path: "/System/Applications/Mail.app", http: false },
    { slug: "music", name: "Music", path: "/System/Applications/Music.app", http: false },
    { slug: "notes", name: "Notes", path: "/System/Applications/Notes.app", http: false },
    { slug: "photos", name: "Photos", path: "/System/Applications/Photos.app", http: false },
    { slug: "quicktime-player", name: "QuickTime Player", path: "/System/Applications/QuickTime Player.app", http: true, compact: "quicktimeplayer", shorthand: ["quicktime"] },
    { slug: "shortcuts", name: "Shortcuts", path: "/System/Applications/Shortcuts.app", http: false },
    { slug: "terminal", name: "Terminal", path: "/System/Applications/Utilities/Terminal.app", http: false, terminal: true },
  ];

  var INSTALLED_APPS = [
    { slug: "brave-browser", name: "Brave Browser", path: "/Applications/Brave Browser.app", http: true, compact: "bravebrowser", shorthand: ["brave"] },
    { slug: "firefox", name: "Firefox", path: "/Applications/Firefox.app", http: true },
    { slug: "ghostty", name: "Ghostty", path: "/Applications/Ghostty.app", http: false, terminal: true },
    { slug: "google-chrome", name: "Google Chrome", path: "/Applications/Google Chrome.app", http: true, compact: "googlechrome", shorthand: ["chrome"] },
    { slug: "iterm", name: "iTerm", path: "/Applications/iTerm.app", http: false, terminal: true, shorthand: ["iterm2"] },
    { slug: "obsidian", name: "Obsidian", path: "/Applications/Obsidian.app", http: false },
    { slug: "visual-studio-code", name: "Visual Studio Code", path: "/Applications/Visual Studio Code.app", http: false, compact: "visualstudiocode" },
    { slug: "vlc", name: "VLC", path: "/Applications/VLC.app", http: true },
  ];

  var ZSH_RESWORDS = {
    "if": 1, "then": 1, "else": 1, "elif": 1, "fi": 1, "case": 1, "esac": 1,
    "for": 1, "while": 1, "until": 1, "do": 1, "done": 1, "in": 1, "function": 1,
    "time": 1, "repeat": 1, "select": 1, "coproc": 1, "nocorrect": 1, "foreach": 1,
  };

  var ZSH_BUILTINS = {
    "cd": 1, "eval": 1, "exec": 1, "exit": 1, "alias": 1, "unalias": 1, "typeset": 1,
    "local": 1, "export": 1, "set": 1, "setopt": 1, "unset": 1, "print": 1, "echo": 1,
    "printf": 1, "pwd": 1, "source": 1, "autoload": 1, "zstyle": 1, "zmodload": 1,
    "command": 1, "builtin": 1, "noglob": 1, "test": 1, "true": 1, "false": 1, "read": 1,
  };

  var EXISTING_ALIASES = {
    "ll": "ls -lh",
    "gst": "git status",
  };

  var EXISTING_FUNCTIONS = {
    "music": "$ZSH/plugins/macos/macos.plugin.zsh",
  };

  var EXISTING_COMMANDS = {
    "calendar": "/usr/bin/calendar",
    "firefox": "/opt/homebrew/bin/firefox",
    "mail": "/usr/bin/mail",
    "open": "/usr/bin/open",
    "shortcuts": "/usr/bin/shortcuts",
    "vlc": "/opt/homebrew/bin/vlc",
  };

  var MOCK_FILES = {
    ".": true,
    "..": true,
    "paper.pdf": true,
    "notes.md": true,
    "doc.pdf": true,
    "notes.txt": true,
    "index.html": true,
    "README.md": true,
    "main.c": true,
  };

  var MOCK_DIRS = {
    "/": true,
    ".": true,
    "..": true,
    "~": true,
    "/tmp": true,
    "/var": true,
    "/Applications": true,
    "/System": true,
    "/System/Applications": true,
  };

  var DOC_EXTENSIONS = {
    html: 1, htm: 1, xhtml: 1, pdf: 1, png: 1, jpg: 1, jpeg: 1, gif: 1, svg: 1,
    webp: 1, heic: 1, tiff: 1, bmp: 1, ico: 1, txt: 1, rtf: 1, doc: 1, docx: 1,
    xls: 1, xlsx: 1, ppt: 1, pptx: 1, csv: 1, tsv: 1, json: 1, jsonl: 1, yaml: 1,
    yml: 1, toml: 1, ini: 1, cfg: 1, conf: 1, log: 1, mp3: 1, mp4: 1, mkv: 1,
    avi: 1, flac: 1, wav: 1, m4a: 1, ogg: 1, webm: 1, dmg: 1, pkg: 1, iso: 1,
    gz: 1, tgz: 1, bz2: 1, xz: 1, "7z": 1, tar: 1,
  };

  var LOCAL_TLDS = {
    local: 1, lan: 1, internal: 1, home: 1, arpa: 1, test: 1, onion: 1,
  };

  /* ------------------------------------------------------------------------
   * Shared Config State (Configurator + Optional Sync to Simulator)
   * ------------------------------------------------------------------------ */
  var cfgState = {
    mapInstalled: "1",
    noglob: "browsers",
    deferInit: "0",
    mapFile: "0",
    customMap: [
      { cmd: "gchrome", app: "Google Chrome" },
    ],
  };

  var simState = {
    mapInstalled: "1",
    noglob: "browsers",
    customMap: [],
    history: [],
    histIdx: -1,
    lastCopyText: "",
  };

  /* ------------------------------------------------------------------------
   * Utility Helpers (Pure DOM, Zero Unsafe HTML Interpolation)
   * ------------------------------------------------------------------------ */
  function clearEl(el) {
    while (el.firstChild) {
      el.removeChild(el.firstChild);
    }
  }

  function makeEl(tag, className, text) {
    var el = document.createElement(tag);
    if (className) el.className = className;
    if (text !== undefined && text !== null) el.textContent = String(text);
    return el;
  }

  function appendPathAwareText(parent, text) {
    var s = String(text || "");
    if (s.indexOf("/") === -1) {
      parent.appendChild(document.createTextNode(s));
      return;
    }
    var segs = s.split("/");
    for (var i = 0; i < segs.length; i++) {
      var chunk = i < segs.length - 1 ? segs[i] + "/" : segs[i];
      if (chunk) parent.appendChild(document.createTextNode(chunk));
      if (i < segs.length - 1 && segs[i + 1]) {
        parent.appendChild(document.createElement("wbr"));
      }
    }
  }

  function appendInlineCode(parent, text) {
    var str = String(text || "");
    var idx = 0;
    while (idx < str.length) {
      var open = str.indexOf("`", idx);
      if (open === -1) {
        appendPathAwareText(parent, str.slice(idx));
        break;
      }
      var close = str.indexOf("`", open + 1);
      if (close === -1) {
        appendPathAwareText(parent, str.slice(idx));
        break;
      }
      if (open > idx) {
        appendPathAwareText(parent, str.slice(idx, open));
      }
      var codeText = str.slice(open + 1, close);
      if (codeText.length > 0) {
        var codeEl = document.createElement("code");
        appendPathAwareText(codeEl, codeText);
        parent.appendChild(codeEl);
      }
      idx = close + 1;
    }
  }

  function matchLocalGlob(pattern) {
    var pat = String(pattern || "");
    var rxStr = "^";
    var i = 0;
    while (i < pat.length) {
      var ch = pat.charAt(i);
      if (ch === "*") {
        rxStr += "[^/]*";
        i++;
      } else if (ch === "?") {
        rxStr += "[^/]";
        i++;
      } else if (ch === "[") {
        var close = pat.indexOf("]", i + 1);
        if (close === -1) {
          return [];
        }
        var cls = pat.slice(i + 1, close);
        if (cls.charAt(0) === "!") cls = "^" + cls.slice(1);
        rxStr += "[" + cls.replace(/\\/g, "\\\\") + "]";
        i = close + 1;
      } else {
        rxStr += ch.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        i++;
      }
    }
    rxStr += "$";
    var rx;
    try {
      rx = new RegExp(rxStr);
    } catch (e) {
      return [];
    }
    var files = Object.keys(MOCK_FILES)
      .filter(function (f) { return f !== "." && f !== ".."; })
      .sort();
    var hits = [];
    for (var fi = 0; fi < files.length; fi++) {
      if (rx.test(files[fi])) hits.push(files[fi]);
    }
    return hits;
  }

  function isValidKey(cmd) {
    return /^[a-z0-9][a-z0-9_-]*$/.test(cmd) && /[a-z]/.test(cmd);
  }

  function zshSingleQuote(str) {
    return "'" + String(str).replace(/'/g, "'\\''") + "'";
  }

  function zshQuoteArg(str) {
    if (str === "") return "''";
    if (/^[A-Za-z0-9_./:@%+,-]+$/.test(str) || /^--[A-Za-z0-9_-]+=[A-Za-z0-9_./:@%+,-]*$/.test(str)) {
      return str;
    }
    return zshSingleQuote(str);
  }

  function copyText(text, btn) {
    var orig = btn.textContent;
    function finish(ok) {
      btn.textContent = ok ? "[copied]" : "[copy failed]";
      btn.setAttribute("aria-pressed", ok ? "true" : "false");
      window.setTimeout(function () {
        btn.textContent = orig;
        btn.removeAttribute("aria-pressed");
      }, 1200);
    }
    if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
      navigator.clipboard.writeText(text).then(
        function () { finish(true); },
        function () { finish(fallbackCopy(text)); }
      );
    } else {
      finish(fallbackCopy(text));
    }
  }

  function fallbackCopy(text) {
    try {
      var ta = document.createElement("textarea");
      ta.value = text;
      ta.setAttribute("readonly", "");
      ta.style.position = "fixed";
      ta.style.left = "-9999px";
      document.body.appendChild(ta);
      ta.select();
      var ok = document.execCommand("copy");
      document.body.removeChild(ta);
      return Boolean(ok);
    } catch (e) {
      return false;
    }
  }

  function padRight(str, width) {
    var s = String(str);
    while (s.length < width) s += " ";
    return s;
  }

  function tokenizeCommand(line) {
    var tokens = [];
    var cur = "";
    var inSingle = false;
    var inDouble = false;
    var escaped = false;
    var hasToken = false;

    for (var i = 0; i < line.length; i++) {
      var ch = line.charAt(i);
      if (escaped) {
        cur += ch;
        escaped = false;
        hasToken = true;
        continue;
      }
      if (inSingle) {
        if (ch === "'") {
          inSingle = false;
        } else {
          cur += ch;
        }
        hasToken = true;
        continue;
      }
      if (inDouble) {
        if (ch === '"') {
          inDouble = false;
        } else if (ch === "\\") {
          escaped = true;
        } else {
          cur += ch;
        }
        hasToken = true;
        continue;
      }
      if (ch === "\\") {
        escaped = true;
        hasToken = true;
      } else if (ch === "'") {
        inSingle = true;
        hasToken = true;
      } else if (ch === '"') {
        inDouble = true;
        hasToken = true;
      } else if (/\s/.test(ch)) {
        if (hasToken) {
          tokens.push(cur);
          cur = "";
          hasToken = false;
        }
      } else {
        cur += ch;
        hasToken = true;
      }
    }
    if (hasToken) tokens.push(cur);
    return tokens;
  }

  /* ------------------------------------------------------------------------
   * Environment Builder (Mirrors _macos_apps_init 1:1)
   * ------------------------------------------------------------------------ */
  function checkCollisionLayer(cmd) {
    if (ZSH_RESWORDS[cmd]) return { layer: "resword", reason: "resword:" + cmd };
    if (ZSH_BUILTINS[cmd]) return { layer: "builtin", reason: "builtin:" + cmd };
    if (EXISTING_ALIASES[cmd]) return { layer: "alias", reason: "alias:" + EXISTING_ALIASES[cmd] };
    if (EXISTING_FUNCTIONS[cmd]) return { layer: "function", reason: "function:" + EXISTING_FUNCTIONS[cmd] };
    if (EXISTING_COMMANDS[cmd]) return { layer: "command", reason: "command:" + EXISTING_COMMANDS[cmd] };
    return null;
  }

  function findCatalogApp(spec) {
    var s = String(spec || "").trim().toLowerCase().replace(/\.app$/, "");
    var all = DEFAULT_APPS.concat(INSTALLED_APPS);
    for (var i = 0; i < all.length; i++) {
      var a = all[i];
      if (a.slug === s || a.name.toLowerCase() === s || a.path.toLowerCase() === s + ".app") {
        return a;
      }
      if (a.compact && a.compact === s) return a;
      if (a.shorthand && a.shorthand.indexOf(s) !== -1) return a;
      if (a.crossVer && a.crossVer.indexOf(s) !== -1) return a;
    }
    return null;
  }

  function buildRuntimeModel(state) {
    var defaultMap = {};
    var installedMap = {};
    var boundApps = {};
    var boundSource = {};
    var collisions = {};
    var noglobAliases = {};
    var pathToMeta = {};

    var mapInstalled = state.mapInstalled === "1" || state.mapInstalled === "map-only";
    var exposeInstalled = state.mapInstalled === "1";

    function tryBind(cmd, appObj, kind, allowShadow) {
      if (!isValidKey(cmd) || cmd === "macos-apps") return false;
      if (boundApps[cmd]) {
        if (kind === "custom") {
          boundApps[cmd] = appObj;
          boundSource[cmd] = "custom";
          delete collisions[cmd];
          return true;
        }
        return false;
      }
      var col = checkCollisionLayer(cmd);
      if (col) {
        if (col.layer === "resword" || col.layer === "builtin" || !allowShadow) {
          collisions[cmd] = col.reason;
          return false;
        }
      }
      boundApps[cmd] = appObj;
      boundSource[cmd] = kind;
      delete collisions[cmd];
      return true;
    }

    // 1. Default macOS apps
    for (var i = 0; i < DEFAULT_APPS.length; i++) {
      var d = DEFAULT_APPS[i];
      defaultMap[d.slug] = d;
      pathToMeta[d.path] = { app: d, category: "default" };
      if (tryBind(d.slug, d, "default", false)) {
        if (d.compact) tryBind(d.compact, d, "default", false);
      } else {
        if (d.compact) tryBind(d.compact, d, "default", false);
        tryBind("app-" + d.slug, d, "fallback", false);
      }
      if (d.shorthand) {
        for (var s = 0; s < d.shorthand.length; s++) {
          tryBind(d.shorthand[s], d, "shorthand", false);
        }
      }
      if (d.crossVer) {
        for (var cv = 0; cv < d.crossVer.length; cv++) {
          tryBind(d.crossVer[cv], d, "shorthand", false);
        }
      }
    }

    // 2. Non-default installed apps
    if (mapInstalled) {
      for (var j = 0; j < INSTALLED_APPS.length; j++) {
        var inst = INSTALLED_APPS[j];
        installedMap[inst.slug] = inst;
        pathToMeta[inst.path] = { app: inst, category: "installed" };
        if (exposeInstalled) {
          if (tryBind(inst.slug, inst, "installed", false)) {
            if (inst.compact) tryBind(inst.compact, inst, "installed", false);
          } else {
            if (inst.compact) tryBind(inst.compact, inst, "installed", false);
            tryBind("app-" + inst.slug, inst, "fallback", false);
          }
          if (inst.shorthand) {
            for (var sh = 0; sh < inst.shorthand.length; sh++) {
              tryBind(inst.shorthand[sh], inst, "shorthand", false);
            }
          }
        }
      }
    }

    // 3. Explicit user ZSH_MACOS_APPS_MAP
    var customList = state.customMap || [];
    for (var k = 0; k < customList.length; k++) {
      var entry = customList[k];
      var resolved = findCatalogApp(entry.app);
      if (resolved) {
        tryBind(entry.cmd, resolved, "custom", true);
      }
    }

    // 4. noglob aliases
    var noglobMode = state.noglob || "browsers";
    if (noglobMode !== "0") {
      var keys = Object.keys(boundApps);
      for (var n = 0; n < keys.length; n++) {
        var ck = keys[n];
        if (EXISTING_ALIASES[ck]) continue;
        if (noglobMode === "all" || boundApps[ck].http) {
          noglobAliases[ck] = "noglob " + ck;
        }
      }
    }

    return {
      defaultMap: defaultMap,
      installedMap: installedMap,
      boundApps: boundApps,
      boundSource: boundSource,
      collisions: collisions,
      noglobAliases: noglobAliases,
      pathToMeta: pathToMeta,
    };
  }

  /* ------------------------------------------------------------------------
   * Exact URL Normalizer (Mirrors _macos_apps_normalize_target 1:1)
   * ------------------------------------------------------------------------ */
  function normalizeTarget(appObj, arg, forceUrl) {
    // Already a full URI scheme (distinguish `host:port` from `scheme:...`)
    if (/^[A-Za-z][A-Za-z0-9+.-]*:/.test(arg)) {
      var afterColon = arg.slice(arg.indexOf(":") + 1);
      if (!/^[0-9]+($|[/?#])/.test(afterColon)) {
        return { value: arg, reason: "explicit URI scheme preserved" };
      }
    }

    if (!forceUrl) {
      if (MOCK_FILES[arg] || /^(\/|\.\/|\.\.\/|~)/.test(arg)) {
        return { value: arg, reason: "local-file precedence (exists or explicit path)" };
      }
      if (!appObj.http) {
        return { value: arg, reason: appObj.terminal ? "terminal bundle (HTTP rewrite disabled)" : "non-HTTP app (passed verbatim)" };
      }
    }

    // Port-only shorthand: `:5173` -> `http://localhost:5173`
    if (/^:[0-9]+($|[/?#])/.test(arg)) {
      return { value: "http://localhost" + arg, reason: "port-only dev shorthand -> http://localhost" + arg };
    }

    var splitIdx = arg.search(/[/?#]/);
    var authority = splitIdx === -1 ? arg : arg.slice(0, splitIdx);
    var rest = splitIdx === -1 ? "" : arg.slice(splitIdx);

    // Bracketed IPv6 literal
    if (/^\[[0-9A-Fa-f:.]+\](:[0-9]+)?$/.test(authority)) {
      var v6Scheme = authority.indexOf("[::1]") === 0 ? "http://" : "https://";
      return { value: v6Scheme + arg, reason: "bracketed IPv6 literal -> " + v6Scheme };
    }

    var host = authority;
    var port = "";
    var portMatch = authority.match(/^(.*):([0-9]+)$/);
    if (portMatch) {
      host = portMatch[1];
      port = portMatch[2];
    } else if (authority.indexOf(":") !== -1) {
      return { value: arg, reason: "non-port colon in authority (left untouched)" };
    }

    var hostLc = host.toLowerCase();

    // localhost / *.localhost
    if (hostLc === "localhost" || /\.localhost$/.test(hostLc)) {
      return { value: "http://" + arg, reason: "localhost authority -> http://" };
    }

    // IPv4 literal (strict base-10 length-bounded octets)
    if (/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/.test(host)) {
      var octs = host.split(".");
      var validIp = true;
      var nums = [];
      for (var i = 0; i < 4; i++) {
        if (octs[i].length > 3) { validIp = false; break; }
        var n = parseInt(octs[i], 10);
        if (isNaN(n) || n < 0 || n > 255) { validIp = false; break; }
        nums.push(n);
      }
      if (validIp) {
        var isPrivate =
          nums[0] === 127 ||
          nums[0] === 10 ||
          (nums[0] === 192 && nums[1] === 168) ||
          (nums[0] === 169 && nums[1] === 254) ||
          (nums[0] === 172 && nums[1] >= 16 && nums[1] <= 31) ||
          host === "0.0.0.0";
        var ipScheme = (isPrivate || port === "80") ? "http://" : "https://";
        return { value: ipScheme + arg, reason: (isPrivate ? "private/loopback" : "public") + " IPv4 -> " + ipScheme };
      }
    }

    // Standard DNS domain (requires >= 2-letter TLD or xn-- punycode)
    if (/^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+([a-z]{2,}|xn--[a-z0-9-]+)$/.test(hostLc)) {
      var tld = hostLc.slice(hostLc.lastIndexOf(".") + 1);
      if (!forceUrl && !rest && !port && DOC_EXTENSIONS[tld]) {
        return { value: arg, reason: "bare filename extension guard (." + tld + " preserved as file)" };
      }
      var dnsScheme = (LOCAL_TLDS[tld] || port === "80") ? "http://" : "https://";
      return {
        value: dnsScheme + arg,
        reason: (forceUrl ? "forced -u/--url domain -> " : "bare domain -> ") + dnsScheme,
      };
    }

    // Single-label LAN host:port (`nas:5000`, `nas:443`)
    if (port && /^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/.test(hostLc) && !/^[0-9]+$/.test(hostLc)) {
      var lanScheme = port === "443" ? "https://" : "http://";
      return { value: lanScheme + arg, reason: "single-label LAN host:port -> " + lanScheme };
    }

    return { value: arg, reason: "non-URL token (passed verbatim)" };
  }

  /* ------------------------------------------------------------------------
   * Core Command Simulator (Dispatch + `macos-apps` CLI)
   * ------------------------------------------------------------------------ */
  function simulateMacosAppsCli(args, model) {
    var sub = args[0] || "help";
    var rest = args.slice(1);
    var stage1 = [
      "Autoloaded CLI function: functions/macos-apps",
      "Self-protection: _macos_apps_try_bind never shadows `macos-apps`",
    ];
    var stage2 = [
      "Subcommand: " + sub + (rest.length ? " " + rest.join(" ") : ""),
      "Active maps: " + Object.keys(model.defaultMap).length + " default, " + Object.keys(model.installedMap).length + " installed, " + Object.keys(model.boundApps).length + " bound",
    ];
    var stage3 = [
      "Execution: 100% pure in-process Zsh (0 forks)",
      "Output formatting: deterministic sorted keys (${(@ko)...})",
    ];

    if (sub === "version" || sub === "-V" || sub === "--version") {
      return {
        layerHit: null,
        stage1Badge: "CLI",
        stage2Badge: "VERSION",
        stage3Badge: "PURE ZSH",
        stage1: stage1,
        stage2: stage2,
        stage3: stage3,
        argv: ["macos-apps", "version"],
        exitCode: 0,
        stdout: "zsh-macos-apps " + VERSION,
        note: "Reports the loaded ZSH_MACOS_APPS_VERSION directly from memory.",
      };
    }

    var USAGE_TEXT = [
      "Usage: macos-apps <subcommand> [options] [args...]",
      "",
      "Subcommands:",
      "  list [--default|--installed|--commands|--collisions|--all] [--json|--tsv]",
      "  map [--zshrc|--sourceable|--json|--tsv|--write <file>]",
      "  open [app] [args...]      Launch any default or installed app",
      "  dry-run <cmd|app> [args]  Print exact /usr/bin/open argv without launching",
      "  which <cmd|app>           Show bundle path, category, URL support & commands",
      "  reload                    Idempotently re-scan & refresh CLI wrappers",
      "  compile                   Compile .zwc wordcode files via zcompile -UR",
      "  doctor                    Read-only health & isolated latency check",
      "  version | help            Print version or usage summary",
    ].join("\n");

    if (sub === "help" || sub === "-h" || sub === "--help") {
      return {
        layerHit: null,
        stage1Badge: "CLI",
        stage2Badge: "USAGE",
        stage3Badge: "PURE ZSH",
        stage1: stage1,
        stage2: stage2,
        stage3: stage3,
        argv: ["macos-apps", "help"],
        exitCode: 0,
        stdout: USAGE_TEXT,
        note: "Full tab completion is auto-registered via `completions/_macos-apps`.",
      };
    }

    if (sub === "compile") {
      if (rest[0] === "-h" || rest[0] === "--help") {
        return {
          layerHit: null,
          stage1Badge: "CLI",
          stage2Badge: "USAGE",
          stage3Badge: "PURE ZSH",
          stage1: stage1,
          stage2: stage2,
          stage3: stage3,
          argv: ["macos-apps", "compile", rest[0]],
          exitCode: 0,
          stdout: "Usage: macos-apps compile\nCompile plugin scripts, functions/*, and completions/* into .zwc wordcode via zcompile -UR.",
          note: "Exits non-zero cleanly on read-only directories such as `/nix/store`.",
        };
      }
      stage3.push("Invokes `zcompile -UR` across 6 plugin, CLI, and completion scripts");
      stage3.push("Verifies target directories are writable before compiling (read-only safe)");
      return {
        layerHit: null,
        stage1Badge: "CLI",
        stage2Badge: "COMPILE",
        stage3Badge: "ZCOMPILE",
        stage1: stage1,
        stage2: stage2,
        stage3: stage3,
        argv: ["macos-apps", "compile"],
        exitCode: 0,
        stdout: "Compiled 6 Zsh wordcode (.zwc) file(s) in ~/.oh-my-zsh/custom/plugins/zsh-macos-apps",
        note: "Bytecode-compiles `macos-apps.zsh`, `zsh-macos-apps.plugin.zsh`, `init.zsh`, `functions/macos-apps`, `completions/_macos-apps`, and `completions/_macos_apps_cmd`.",
      };
    }

    if (sub === "map") {
      var fmt = "sourceable";
      var writeTarget = "";
      for (var i = 0; i < rest.length; i++) {
        var mopt = rest[i];
        if (mopt === "--zshrc") fmt = "zshrc";
        else if (mopt === "--json") fmt = "json";
        else if (mopt === "--tsv") fmt = "tsv";
        else if (mopt === "--sourceable") fmt = "sourceable";
        else if (mopt === "--write") {
          if (i + 1 >= rest.length || !rest[i + 1]) {
            return {
              layerHit: null,
              stage1Badge: "CLI",
              stage2Badge: "ERROR",
              stage3Badge: "EXIT 2",
              stage1: stage1,
              stage2: stage2,
              stage3: stage3.concat(["Option `--write` requires a file path -> exit 2"]),
              argv: ["macos-apps"].concat(args),
              exitCode: 2,
              stdout: "macos-apps map: --write requires a file path",
              note: "Pass a destination file path (e.g. `macos-apps map --write /tmp/map.zsh`).",
            };
          }
          writeTarget = rest[++i];
        } else if (mopt.indexOf("--write=") === 0) {
          writeTarget = mopt.slice(8);
          if (!writeTarget) {
            return {
              layerHit: null,
              stage1Badge: "CLI",
              stage2Badge: "ERROR",
              stage3Badge: "EXIT 2",
              stage1: stage1,
              stage2: stage2,
              stage3: stage3.concat(["Option `--write=` requires a non-empty file path -> exit 2"]),
              argv: ["macos-apps"].concat(args),
              exitCode: 2,
              stdout: "macos-apps map: --write requires a file path",
              note: "Pass a destination file path (e.g. `macos-apps map --write=/tmp/map.zsh`).",
            };
          }
        } else if (mopt === "-h" || mopt === "--help") {
          return {
            layerHit: null,
            stage1Badge: "CLI",
            stage2Badge: "USAGE",
            stage3Badge: "PURE ZSH",
            stage1: stage1,
            stage2: stage2,
            stage3: stage3,
            argv: ["macos-apps"].concat(args),
            exitCode: 0,
            stdout: USAGE_TEXT,
            note: "Shows `macos-apps` CLI usage summary.",
          };
        } else {
          return {
            layerHit: null,
            stage1Badge: "CLI",
            stage2Badge: "ERROR",
            stage3Badge: "EXIT 2",
            stage1: stage1,
            stage2: stage2,
            stage3: stage3.concat(["Rejected unknown option `" + mopt + "` -> exit 2"]),
            argv: ["macos-apps"].concat(args),
            exitCode: 2,
            stdout: "macos-apps map: unknown option '" + mopt + "'",
            note: "Valid `macos-apps map` flags: `--sourceable`, `--zshrc`, `--json`, `--tsv`, `--write <file>`, `-h`/`--help`.",
          };
        }
      }
      // Ephemeral scan even when MAP_INSTALLED=0 (matches functions/macos-apps line 250)
      var eff = INSTALLED_APPS.slice().sort(function (a, b) {
        return a.slug < b.slug ? -1 : a.slug > b.slug ? 1 : 0;
      });
      stage2.push(
        Object.keys(model.installedMap).length > 0
          ? "Source: in-memory `$MACOS_INSTALLED_APPS`"
          : "`MAP_INSTALLED=0` -> ephemeral pure-Zsh scan (Cryptex Safari excluded)"
      );
      if (writeTarget) {
        var isDirTarget = Boolean(MOCK_DIRS[writeTarget]) || writeTarget.charAt(writeTarget.length - 1) === "/";
        if (isDirTarget) {
          stage3.push("Refused directory target `" + writeTarget + "` via `[[ -d \"$target_file\" || \"$target_file\" == */ ]]` before touching temp files");
          return {
            layerHit: null,
            stage1Badge: "CLI",
            stage2Badge: "REFUSED",
            stage3Badge: "DIR GUARD",
            stage1: stage1,
            stage2: stage2,
            stage3: stage3,
            argv: ["macos-apps"].concat(args),
            exitCode: 1,
            stdout: "macos-apps: target path is a directory: " + writeTarget + "\nmacos-apps map: failed to write " + writeTarget,
            note: "`_macos_apps_write_map_file` refuses both symlink (`-L`) and directory (`-d`) targets before creating any `.tmp.*` file.",
          };
        }
        var previewLines = [
          "Wrote " + eff.length + " installed non-default macOS apps to " + writeTarget,
          "# (Browser dry-run preview — atomic sysopen -w -o creat,excl,nofollow -m 0600 -> zf_mv)",
          "typeset -gA MACOS_INSTALLED_APPS=(",
        ];
        for (var wi = 0; wi < eff.length; wi++) {
          previewLines.push("  [" + zshSingleQuote(eff[wi].slug) + "]=" + zshSingleQuote(eff[wi].path));
        }
        previewLines.push(")");
        stage3.push("Atomic 0600 write via `sysopen -w -o creat,excl,nofollow -m 0600` + `zf_mv` (0 forks; symlink & directory targets refused)");
        return {
          layerHit: null,
          stage1Badge: "CLI",
          stage2Badge: "WRITE 0600",
          stage3Badge: "SYSOPEN",
          stage1: stage1,
          stage2: stage2,
          stage3: stage3,
          argv: ["macos-apps"].concat(args),
          exitCode: 0,
          stdout: previewLines.join("\n"),
          note: "Dry-run preview of atomic mode-`0600` persistence to `" + writeTarget + "` (skips disk write when unchanged).",
        };
      }
      var outLines = [];
      if (fmt === "zshrc") {
        outLines.push("# ~/.zshrc configuration for non-default installed macOS applications:");
        outLines.push("ZSH_MACOS_APPS_MAP_INSTALLED=1");
        outLines.push("typeset -gA ZSH_MACOS_APPS_MAP=(");
        for (var zi = 0; zi < eff.length; zi++) {
          outLines.push("  " + padRight(zshSingleQuote(eff[zi].slug), 30) + " " + zshSingleQuote(eff[zi].name));
        }
        outLines.push(")");
      } else if (fmt === "json") {
        outLines.push("{");
        for (var ji = 0; ji < eff.length; ji++) {
          var comma = ji === eff.length - 1 ? "" : ",";
          outLines.push('  "' + eff[ji].slug + '": "' + eff[ji].path + '"' + comma);
        }
        outLines.push("}");
      } else if (fmt === "tsv") {
        for (var ti = 0; ti < eff.length; ti++) {
          outLines.push(eff[ti].slug + "\t" + eff[ti].name + "\t" + eff[ti].path);
        }
      } else {
        outLines.push("typeset -gA MACOS_INSTALLED_APPS=(");
        for (var si = 0; si < eff.length; si++) {
          outLines.push("  [" + zshSingleQuote(eff[si].slug) + "]=" + zshSingleQuote(eff[si].path));
        }
        outLines.push(")");
      }
      return {
        layerHit: null,
        stage1Badge: "CLI",
        stage2Badge: fmt.toUpperCase(),
        stage3Badge: "0 FORKS",
        stage1: stage1,
        stage2: stage2,
        stage3: stage3,
        argv: ["macos-apps"].concat(args),
        exitCode: 0,
        stdout: outLines.join("\n"),
        note: fmt === "zshrc"
          ? "Ready to paste directly into `~/.zshrc`. Cryptex and Monterey `Safari.app` are strictly excluded."
          : "Sourceable Zsh associative array (slug -> canonical `:A` `.app` path). Use `--write <file>` for atomic `0600` persistence.",
      };
    }

    if (sub === "list" || sub === "ls") {
      var scope = "commands";
      var lfmt = "table";
      for (var li = 0; li < rest.length; li++) {
        var opt = rest[li];
        if (opt === "--default" || opt === "-d") scope = "default";
        else if (opt === "--installed" || opt === "-i") scope = "installed";
        else if (opt === "--collisions" || opt === "-x") scope = "collisions";
        else if (opt === "--all" || opt === "-a") scope = "all";
        else if (opt === "--commands" || opt === "-c") scope = "commands";
        else if (opt === "--json") lfmt = "json";
        else if (opt === "--tsv") lfmt = "tsv";
        else if (opt === "-h" || opt === "--help") {
          return {
            layerHit: null,
            stage1Badge: "CLI",
            stage2Badge: "USAGE",
            stage3Badge: "PURE ZSH",
            stage1: stage1,
            stage2: stage2,
            stage3: stage3,
            argv: ["macos-apps"].concat(args),
            exitCode: 0,
            stdout: USAGE_TEXT,
            note: "Shows `macos-apps` CLI usage summary.",
          };
        } else {
          return {
            layerHit: null,
            stage1Badge: "CLI",
            stage2Badge: "ERROR",
            stage3Badge: "EXIT 2",
            stage1: stage1,
            stage2: stage2,
            stage3: stage3.concat(["Rejected unknown option `" + opt + "` -> exit 2"]),
            argv: ["macos-apps"].concat(args),
            exitCode: 2,
            stdout: "macos-apps list: unknown option '" + opt + "'",
            note: "Valid `macos-apps list` flags: `-d`/`--default`, `-i`/`--installed`, `-c`/`--commands`, `-x`/`--collisions`, `-a`/`--all`, `--json`, `--tsv`, `-h`/`--help`.",
          };
        }
      }
      var rows = [];
      if (scope === "collisions") {
        Object.keys(model.collisions).sort().forEach(function (k) {
          rows.push({ key: k, kind: "collision", target: model.collisions[k] });
        });
      } else if (scope === "default") {
        Object.keys(model.defaultMap).sort().forEach(function (k) {
          rows.push({ key: k, kind: "default", target: model.defaultMap[k].path });
        });
      } else if (scope === "installed") {
        Object.keys(model.installedMap).sort().forEach(function (k) {
          rows.push({ key: k, kind: "installed", target: model.installedMap[k].path });
        });
      } else if (scope === "all") {
        Object.keys(model.defaultMap).sort().forEach(function (k) {
          rows.push({ key: k, kind: "default", target: model.defaultMap[k].path });
        });
        Object.keys(model.installedMap).sort().forEach(function (k) {
          rows.push({ key: k, kind: "installed", target: model.installedMap[k].path });
        });
      } else {
        Object.keys(model.boundApps).sort().forEach(function (k) {
          rows.push({ key: k, kind: model.boundSource[k] || "command", target: model.boundApps[k].path });
        });
      }

      var listOut;
      if (lfmt === "json") {
        var jsonLines = ["["];
        for (var rj = 0; rj < rows.length; rj++) {
          var rComma = rj === rows.length - 1 ? "" : ",";
          jsonLines.push('  {"key":"' + rows[rj].key + '","kind":"' + rows[rj].kind + '","target":"' + rows[rj].target + '"}' + rComma);
        }
        jsonLines.push("]");
        listOut = jsonLines.join("\n");
      } else if (lfmt === "tsv") {
        listOut = rows.map(function (r) { return r.key + "\t" + r.kind + "\t" + r.target; }).join("\n") || "(empty)";
      } else if (rows.length === 0) {
        listOut = (scope === "installed" && simState.mapInstalled === "0")
          ? "No non-default installed apps mapped (set ZSH_MACOS_APPS_MAP_INSTALLED=1 in ~/.zshrc)."
          : "(empty)";
      } else {
        listOut = rows.map(function (r) {
          return padRight(r.key, 24) + "  " + padRight("[" + r.kind + "]", 12) + "  " + r.target;
        }).join("\n");
      }

      return {
        layerHit: scope === "collisions" ? "command" : null,
        stage1Badge: "CLI",
        stage2Badge: scope.toUpperCase(),
        stage3Badge: lfmt.toUpperCase(),
        stage1: stage1,
        stage2: stage2,
        stage3: stage3,
        argv: ["macos-apps"].concat(args),
        exitCode: 0,
        stdout: listOut,
        note: scope === "collisions"
          ? "Every preserved POSIX binary, OMZ function, and Homebrew CLI is audited here while remaining accessible via `app-<slug>`."
          : "Showing " + rows.length + " entry/entries for scope `" + scope + "`.",
      };
    }

    if (sub === "doctor") {
      var defCount = Object.keys(model.defaultMap).length;
      var instCount = Object.keys(model.installedMap).length;
      var cmdCount = Object.keys(model.boundApps).length;
      var colCount = Object.keys(model.collisions).length;
      var docLines = [
        "zsh-macos-apps " + VERSION + " doctor",
        "  [OK] open binary: /usr/bin/open",
        "  [OK] plugin dir: ~/.oh-my-zsh/custom/plugins/zsh-macos-apps",
        "  [OK] default macOS apps mapped: " + defCount + " (sandbox catalog)",
        "  [OK] non-default installed apps mapped: " + instCount + " (ZSH_MACOS_APPS_MAP_INSTALLED=" + simState.mapInstalled + ")",
        "  [OK] active CLI commands bound: " + cmdCount,
        "  [OK] protected command collisions: " + colCount,
        "  [OK] skipped unslugifiable/numeric bundles: 0",
        "  [OK] reload latency (isolated): <15 ms (typical zero-fork scan)",
      ];
      stage3.push("Read-only check: isolated subshell benchmark, zero mutation of live bindings or disk");
      return {
        layerHit: null,
        stage1Badge: "CLI",
        stage2Badge: "DOCTOR",
        stage3Badge: "READ-ONLY",
        stage1: stage1,
        stage2: stage2,
        stage3: stage3,
        argv: ["macos-apps", "doctor"],
        exitCode: 0,
        stdout: docLines.join("\n"),
        note: "Strictly read-only health diagnostic: never alters live shell bindings or writes `ZSH_MACOS_APPS_MAP_FILE`.",
      };
    }

    if (sub === "which" || sub === "info") {
      var q = rest[0] || "";
      if (q === "-h" || q === "--help") {
        return {
          layerHit: null,
          stage1Badge: "CLI",
          stage2Badge: "USAGE",
          stage3Badge: "PURE ZSH",
          stage1: stage1,
          stage2: stage2,
          stage3: stage3,
          argv: ["macos-apps", sub, q],
          exitCode: 0,
          stdout: "Usage: macos-apps which <cmd|app>\nShow bundle path, category, HTTP/URL capability, and bound CLI commands.",
          note: "Inspects canonical `:A` path, OS/installed category, HTTP capability, and bound commands.",
        };
      }
      if (!q) {
        return {
          layerHit: null,
          stage1Badge: "CLI",
          stage2Badge: "ERROR",
          stage3Badge: "EXIT 2",
          stage1: stage1,
          stage2: stage2,
          stage3: stage3,
          argv: ["macos-apps", "which"],
          exitCode: 2,
          stdout: "Usage: macos-apps which <cmd|app>",
          note: "Pass a bound command, slug, or app display name (e.g. `macos-apps which safari`).",
        };
      }
      var targetApp = model.boundApps[q] || findCatalogApp(q);
      if (!targetApp) {
        return {
          layerHit: null,
          stage1Badge: "CLI",
          stage2Badge: "MISS",
          stage3Badge: "EXIT 1",
          stage1: stage1,
          stage2: stage2,
          stage3: stage3,
          argv: ["macos-apps", "which", q],
          exitCode: 1,
          stdout: "macos-apps which: not found: " + q,
          note: "No discovered default or installed bundle matched `" + q + "`.",
        };
      }
      var isDef = Boolean(model.defaultMap[targetApp.slug]);
      var cmdsFor = Object.keys(model.boundApps).sort().filter(function (c) {
        return model.boundApps[c].path === targetApp.path;
      });
      return {
        layerHit: null,
        stage1Badge: "CLI",
        stage2Badge: isDef ? "DEFAULT" : "INSTALLED",
        stage3Badge: targetApp.http ? "HTTP:YES" : "HTTP:NO",
        stage1: stage1,
        stage2: stage2,
        stage3: stage3,
        argv: ["macos-apps", "which", q],
        exitCode: 0,
        stdout: [
          "Application: " + targetApp.name,
          "Bundle Path: " + targetApp.path,
          "Category:    " + (isDef ? "default" : "installed"),
          "HTTP/URLs:   " + (targetApp.http ? "yes" : "no"),
          "Commands:    " + (cmdsFor.length ? cmdsFor.join(", ") : "(none bound)"),
        ].join("\n"),
        note: "Inspects canonical `:A` path, OS/installed classification, HTTP URL capability, and all bound aliases.",
      };
    }

    if (sub === "dry-run" || sub === "open" || sub === "run" || sub === "launch") {
      if (rest[0] === "-h" || rest[0] === "--help") {
        var helpText = sub === "dry-run"
          ? "Usage: macos-apps dry-run <cmd|app> [open-flags...] [files|URLs...] [--args ...]\nPrint the exact resolved /usr/bin/open invocation without launching."
          : "Usage: macos-apps open [app] [open-flags...] [files|URLs...] [--args ...]\nLaunch any default or installed macOS application (interactive fzf picker if app omitted).";
        return {
          layerHit: null,
          stage1Badge: "CLI",
          stage2Badge: "USAGE",
          stage3Badge: "PURE ZSH",
          stage1: stage1,
          stage2: stage2,
          stage3: stage3,
          argv: ["macos-apps", sub, rest[0]],
          exitCode: 0,
          stdout: helpText,
          note: "Usage summary for `macos-apps " + sub + "` (matches `functions/macos-apps`).",
        };
      }
      if (rest.length === 0) {
        return {
          layerHit: null,
          stage1Badge: "CLI",
          stage2Badge: "USAGE",
          stage3Badge: "EXIT 2",
          stage1: stage1,
          stage2: stage2,
          stage3: stage3,
          argv: ["macos-apps", sub],
          exitCode: 2,
          stdout: "Usage: macos-apps " + sub + " <cmd|app> [args...]",
          note: "Specify a command, slug, or app name (e.g. `macos-apps dry-run chrome localhost:3000`).",
        };
      }
      var spec = rest[0];
      var subArgs = rest.slice(1);
      var appObj = model.boundApps[spec] || findCatalogApp(spec);
      if (!appObj) {
        return {
          layerHit: null,
          stage1Badge: "CLI",
          stage2Badge: "MISS",
          stage3Badge: "EXIT 1",
          stage1: stage1,
          stage2: stage2,
          stage3: stage3,
          argv: ["macos-apps", sub, spec],
          exitCode: 1,
          stdout: "macos-apps open: application not found: " + spec,
          note: "Could not resolve `" + spec + "` in default or installed application directories.",
        };
      }
      var dis = runDispatchEngine("macos-apps " + sub + " (" + spec + ")", appObj, subArgs, false, true);
      dis.stage1 = [
        "Invoked via autoloaded CLI `macos-apps " + sub + "`",
        "Works even in `map-only` mode or for colliding apps like `mail` / `firefox`",
      ];
      dis.stage2 = [
        "Resolved spec `" + spec + "` -> " + appObj.path,
        "Category: " + (model.defaultMap[appObj.slug] ? "default (`$MACOS_DEFAULT_APPS`)" : "installed (`$MACOS_INSTALLED_APPS`)"),
      ];
      return dis;
    }

    if (sub === "reload" || sub === "refresh") {
      return {
        layerHit: null,
        stage1Badge: "CLI",
        stage2Badge: "RELOAD",
        stage3Badge: "IDEMPOTENT",
        stage1: [
          "Unregisters only plugin-owned unchanged wrappers (`_MACOS_APPS_WRAPPER_BODY` match)",
          "User-overridden functions are preserved untouched",
        ],
        stage2: stage2,
        stage3: stage3,
        argv: ["macos-apps", "reload"],
        exitCode: 0,
        stdout: "Reloaded zsh-macos-apps (<15 ms simulated): " +
          Object.keys(model.defaultMap).length + " default, " +
          Object.keys(model.installedMap).length + " installed, " +
          Object.keys(model.boundApps).length + " active commands.",
        note: "Re-scans application directories and refreshes bindings in-process with zero forks.",
      };
    }

    return {
      layerHit: null,
      stage1Badge: "CLI",
      stage2Badge: "UNKNOWN",
      stage3Badge: "EXIT 2",
      stage1: stage1,
      stage2: stage2,
      stage3: stage3,
      argv: ["macos-apps"].concat(args),
      exitCode: 2,
      stdout: "macos-apps: unknown subcommand '" + sub + "'\nRun `macos-apps help` for usage.",
      note: "Unrecognized subcommand exits cleanly with code 2.",
    };
  }

  function runDispatchEngine(cmdName, appObj, args, hasNoglob, forceDryRun) {
    var openFlags = [];
    var rawTargets = [];
    var appArgs = [];
    var seenDdash = false;
    var dryRun = Boolean(forceDryRun);
    var stage3 = [];

    if (hasNoglob) {
      stage3.push("Wrapper alias: `alias " + cmdName + "='noglob " + cmdName + "'` (unquoted ?, [, ] safe)");
    } else {
      stage3.push("Wrapper alias: direct function dispatch (no noglob wrapper)");
    }

    var idx = 0;
    while (idx < args.length) {
      var tok = args[idx];
      if (seenDdash) {
        rawTargets.push(tok);
        idx++;
        continue;
      }
      if (tok === "--print-cmd" || tok === "--dry-run-open") {
        dryRun = true;
        stage3.push("Flag `" + tok + "`: dry-run mode enabled (prints argv, launches nothing)");
        idx++;
        continue;
      }
      if (tok === "--") {
        seenDdash = true;
        stage3.push("End-of-options `--`: leading-dash filenames rewritten to `./-...`");
        idx++;
        continue;
      }
      if (tok === "--args") {
        appArgs = args.slice(idx);
        stage3.push("`--args`: forwarding " + (appArgs.length - 1) + " trailing argument(s) to app main()");
        break;
      }
      if (/^-[fFWRngjh]+$/.test(tok) || /^--(fresh|reveal|new|background|hide|wait-apps|header)$/.test(tok)) {
        openFlags.push(tok);
        stage3.push("Hoisted open(1) flag `" + tok + "` before `-a " + appObj.name + ".app`");
        idx++;
        continue;
      }
      if (/^-a.*$/.test(tok) || /^-[fFWRngjhet]+a.*$/.test(tok)) {
        var errA = cmdName + ": option '-a' (application) conflicts with '-a " + appObj.path + "' (use 'open -a' directly)";
        stage3.push("Rejected conflicting flag `" + tok + "` -> exit 2");
        return {
          layerHit: null,
          stage1Badge: "BOUND",
          stage2Badge: "RESOLVED",
          stage3Badge: "CONFLICT",
          stage1: [],
          stage2: [],
          stage3: stage3,
          argv: [cmdName].concat(args),
          exitCode: 2,
          stdout: errA,
          note: "Conflicting `-a`/`-b`/`-e`/`-t` flags are caught before invoking `/usr/bin/open` with a clear exit-2 diagnostic.",
        };
      }
      if (/^-b.*$/.test(tok) || /^-[fFWRngjhet]+b.*$/.test(tok)) {
        var errB = cmdName + ": option '-b' (bundle identifier) conflicts with '-a " + appObj.path + "' (use 'open -b' directly)";
        stage3.push("Rejected conflicting flag `" + tok + "` -> exit 2");
        return {
          layerHit: null,
          stage1Badge: "BOUND",
          stage2Badge: "RESOLVED",
          stage3Badge: "CONFLICT",
          stage1: [],
          stage2: [],
          stage3: stage3,
          argv: [cmdName].concat(args),
          exitCode: 2,
          stdout: errB,
          note: "Conflicting `-a`/`-b`/`-e`/`-t` flags are caught before invoking `/usr/bin/open` with a clear exit-2 diagnostic.",
        };
      }
      if (tok === "-e" || tok === "-t" || /^-[fFWRngjhet]+$/.test(tok)) {
        var isE = tok.indexOf("e") !== -1;
        var errMsg = isE
          ? cmdName + ": option '-e' (TextEdit) conflicts with '-a " + appObj.path + "' (use 'open -e' or 'textedit' directly)"
          : cmdName + ": option '-t' (default text editor) conflicts with '-a " + appObj.path + "' (use 'open -t' directly)";
        stage3.push("Rejected conflicting flag `" + tok + "` -> exit 2");
        return {
          layerHit: null,
          stage1Badge: "BOUND",
          stage2Badge: "RESOLVED",
          stage3Badge: "CONFLICT",
          stage1: [],
          stage2: [],
          stage3: stage3,
          argv: [cmdName].concat(args),
          exitCode: 2,
          stdout: errMsg,
          note: "Conflicting `-a`/`-b`/`-e`/`-t` flags are caught before invoking `/usr/bin/open` with a clear exit-2 diagnostic.",
        };
      }
      if (tok === "-u" || tok === "--url") {
        if (idx + 1 >= args.length) {
          return {
            layerHit: null,
            stage1Badge: "BOUND",
            stage2Badge: "RESOLVED",
            stage3Badge: "MISSING ARG",
            stage1: [],
            stage2: [],
            stage3: stage3.concat(["Option `" + tok + "` requires a URL argument -> exit 2"]),
            argv: [cmdName].concat(args),
            exitCode: 2,
            stdout: cmdName + ": option '" + tok + "' requires an argument",
            note: "Missing value for `-u`/`--url` exits 2 safely.",
          };
        }
        var uNorm = normalizeTarget(appObj, args[idx + 1], true);
        openFlags.push(tok, uNorm.value);
        stage3.push("Forced URL flag `" + tok + "` -> `" + uNorm.value + "` (" + uNorm.reason + "), hoisted before `-a`");
        idx += 2;
        continue;
      }
      if (tok.indexOf("--url=") === 0) {
        var eqNorm = normalizeTarget(appObj, tok.slice(6), true);
        openFlags.push("--url=" + eqNorm.value);
        stage3.push("Forced `--url=` -> `" + eqNorm.value + "` (" + eqNorm.reason + ")");
        idx++;
        continue;
      }
      if (/^-u.+$/.test(tok)) {
        var attNorm = normalizeTarget(appObj, tok.slice(2), true);
        openFlags.push("-u", attNorm.value);
        stage3.push("Attached `-u` -> `-u " + attNorm.value + "` (" + attNorm.reason + ")");
        idx++;
        continue;
      }
      if (/^-[fFWRngjh]+u$/.test(tok)) {
        if (idx + 1 >= args.length) {
          return {
            layerHit: null,
            stage1Badge: "BOUND",
            stage2Badge: "RESOLVED",
            stage3Badge: "MISSING ARG",
            stage1: [],
            stage2: [],
            stage3: stage3.concat(["Combined flag `" + tok + "` requires a URL argument -> exit 2"]),
            argv: [cmdName].concat(args),
            exitCode: 2,
            stdout: cmdName + ": option '-u' requires an argument",
            note: "Combined short option ending in `u` requires an argument.",
          };
        }
        var pref = tok.slice(0, -1);
        var combNorm = normalizeTarget(appObj, args[idx + 1], true);
        openFlags.push(pref, "-u", combNorm.value);
        stage3.push("Split combined flag `" + tok + "` -> `" + pref + " -u " + combNorm.value + "`");
        idx += 2;
        continue;
      }
      var combAttU = tok.match(/^(-[fFWRngjh]+)u(.+)$/);
      if (combAttU) {
        var caNorm = normalizeTarget(appObj, combAttU[2], true);
        openFlags.push(combAttU[1], "-u", caNorm.value);
        stage3.push("Split combined attached flag `" + tok + "` -> `" + combAttU[1] + " -u " + caNorm.value + "` (" + caNorm.reason + ")");
        idx++;
        continue;
      }
      if (/^-(s|i|o)$/.test(tok) || /^--(env|stdin|stdout|stderr|arch)$/.test(tok)) {
        if (idx + 1 >= args.length) {
          return {
            layerHit: null,
            stage1Badge: "BOUND",
            stage2Badge: "RESOLVED",
            stage3Badge: "MISSING ARG",
            stage1: [],
            stage2: [],
            stage3: stage3.concat(["Option `" + tok + "` requires an argument -> exit 2"]),
            argv: [cmdName].concat(args),
            exitCode: 2,
            stdout: cmdName + ": option '" + tok + "' requires an argument",
            note: "Value flag requires an explicit argument.",
          };
        }
        openFlags.push(tok, args[idx + 1]);
        stage3.push("Hoisted value flag `" + tok + " " + args[idx + 1] + "` before `-a`");
        idx += 2;
        continue;
      }
      if (/^-[sio].+$/.test(tok)) {
        openFlags.push(tok.slice(0, 2), tok.slice(2));
        stage3.push("Split attached flag `" + tok + "` -> `" + tok.slice(0, 2) + " " + tok.slice(2) + "` before `-a`");
        idx++;
        continue;
      }
      var combValFlag = tok.match(/^(-[fFWRngjh]+)([sio])$/);
      if (combValFlag) {
        if (idx + 1 >= args.length) {
          return {
            layerHit: null,
            stage1Badge: "BOUND",
            stage2Badge: "RESOLVED",
            stage3Badge: "MISSING ARG",
            stage1: [],
            stage2: [],
            stage3: stage3.concat(["Combined flag `" + tok + "` requires an argument -> exit 2"]),
            argv: [cmdName].concat(args),
            exitCode: 2,
            stdout: cmdName + ": option '-" + combValFlag[2] + "' requires an argument",
            note: "Combined short value flag requires an explicit argument.",
          };
        }
        openFlags.push(combValFlag[1], "-" + combValFlag[2], args[idx + 1]);
        stage3.push("Split combined flag `" + tok + " " + args[idx + 1] + "` -> `" + combValFlag[1] + " -" + combValFlag[2] + " " + args[idx + 1] + "` before `-a`");
        idx += 2;
        continue;
      }
      var combAttVal = tok.match(/^(-[fFWRngjh]+)([sio])(.+)$/);
      if (combAttVal) {
        openFlags.push(combAttVal[1], "-" + combAttVal[2], combAttVal[3]);
        stage3.push("Split combined attached flag `" + tok + "` -> `" + combAttVal[1] + " -" + combAttVal[2] + " " + combAttVal[3] + "` before `-a`");
        idx++;
        continue;
      }
      if (/^--(env|stdin|stdout|stderr|arch)=.*$/.test(tok)) {
        openFlags.push(tok);
        stage3.push("Hoisted long option `" + tok + "` before `-a " + appObj.name + ".app`");
        idx++;
        continue;
      }
      rawTargets.push(tok);
      idx++;
    }

    var finalTargets = [];
    var securityGuardHit = false;
    var blockedRawToken = "";
    for (var ti = 0; ti < rawTargets.length; ti++) {
      var raw = rawTargets[ti];
      var res = normalizeTarget(appObj, raw, false);
      var norm = res.value;
      var hasUriScheme = /^[A-Za-z][A-Za-z0-9+.-]*:/.test(raw);
      var hasGlobMeta = /[*?\[]/.test(raw);

      // Mirror glob qualifier security guard & safe local globbing (macos-apps.zsh lines 645-662)
      if (norm === raw && !MOCK_FILES[raw] && !hasUriScheme && hasGlobMeta) {
        if (/[()]/.test(raw)) {
          securityGuardHit = true;
          blockedRawToken = raw;
          stage3.push("BLOCKED bare glob qualifier `" + raw + "`: outer `*[\\(\\)]*` filter skipped `$~raw` + inner `no_bare_glob_qual` isolation -> 0 command execution");
        } else if (!/\?.*=/.test(raw)) {
          var globHits = matchLocalGlob(raw);
          if (globHits.length > 0) {
            for (var gi = 0; gi < globHits.length; gi++) {
              var hit = globHits[gi];
              if (hit.charAt(0) === "-") hit = "./" + hit;
              finalTargets.push(hit);
            }
            stage3.push("Safe local glob `" + raw + "` (`no_bare_glob_qual`) -> expanded to " + globHits.map(function (h) { return "`" + h + "`"; }).join(", "));
            continue;
          }
          stage3.push("Target `" + raw + "` -> `" + norm + "` (no local glob match; passed verbatim)");
        } else {
          stage3.push("Target `" + raw + "` -> `" + norm + "` (" + res.reason + ")");
        }
      } else {
        stage3.push("Target `" + raw + "` -> `" + norm + "` (" + res.reason + ")");
      }

      if (norm.charAt(0) === "-" && (MOCK_FILES[norm] || seenDdash)) {
        norm = "./" + norm;
        stage3.push("Leading-dash filename rewritten safely to `" + norm + "`");
      }
      finalTargets.push(norm);
    }

    if (rawTargets.length === 0 && openFlags.length === 0) {
      stage3.push("Zero targets: opens/focuses `" + appObj.name + ".app` directly");
    }

    var argv = ["/usr/bin/open"].concat(openFlags, ["-a", appObj.path], finalTargets, appArgs);
    var quotedLine = argv.map(zshQuoteArg).join(" ");

    var note;
    if (securityGuardHit) {
      note = "Security invariant verified: `" + blockedRawToken + "` NEVER executes. Passed verbatim as a literal string argument to `/usr/bin/open` (and printed safely via `--print-cmd`).";
    } else if (dryRun) {
      note = "Dry-run output (`--print-cmd`): exact Zsh `${(@q-)argv_exec}` command printed without launching any macOS GUI window.";
    } else {
      note = "Zero startup forks, zero `eval`. In Zsh this invokes `command /usr/bin/open ...` directly with canonical flag ordering.";
    }

    return {
      layerHit: null,
      stage1Badge: "CLEAN",
      stage2Badge: "RESOLVED",
      stage3Badge: securityGuardHit ? "ACE BLOCKED" : (hasNoglob ? "NOGLOB" : "DIRECT"),
      stage1: [],
      stage2: [],
      stage3: stage3,
      argv: argv,
      exitCode: 0,
      stdout: quotedLine,
      note: note,
    };
  }

  function simulateCommand(rawInput) {
    var trimmed = String(rawInput || "").trim();
    var model = buildRuntimeModel(simState);

    if (!trimmed) {
      return {
        layerHit: null,
        stage1Badge: "IDLE",
        stage2Badge: "NONE",
        stage3Badge: "WAIT",
        stage1: ["Enter a command or click any scenario chip above."],
        stage2: ["Default OS apps: " + Object.keys(model.defaultMap).length, "Installed apps: " + Object.keys(model.installedMap).length],
        stage3: ["Waiting for Zsh tokens..."],
        argv: [],
        exitCode: 0,
        stdout: "# Ready. Try `safari example.com` or `macos-apps doctor`.",
        note: "Type any command to trace the 4-stage resolution pipeline.",
      };
    }

    var tokens = tokenizeCommand(trimmed);
    var cmd = tokens[0];
    var args = tokens.slice(1);

    if (cmd === "macos-apps") {
      return simulateMacosAppsCli(args, model);
    }

    // Check if bound by zsh-macos-apps
    if (model.boundApps[cmd]) {
      var appObj = model.boundApps[cmd];
      var src = model.boundSource[cmd];
      var hasNoglob = Boolean(model.noglobAliases[cmd]);
      var res = runDispatchEngine(cmd, appObj, args, hasNoglob, false);

      res.stage1 = [
        "5-layer check on `" + cmd + "`: no collision in $reswords, $builtins, $aliases, $functions, or $commands",
        "Bound via single zero-eval `function \"${bound_cmds[@]}\"` wrapper (`funcstack[2]` safe)",
      ];
      res.stage1Badge = "FREE";

      var catLabel = model.defaultMap[appObj.slug] ? "$MACOS_DEFAULT_APPS" : "$MACOS_INSTALLED_APPS";
      res.stage2 = [
        "Map hit: $MACOS_APPS[" + cmd + "] -> " + appObj.path,
        "Provenance: [" + src + "] (" + catLabel + ")",
        appObj.cryptex
          ? "Cryptex `:A` canonicalization: /Applications/Safari.app -> /System/Volumes/Preboot/Cryptexes/... (Monterey real-bundle parity included)"
          : "HTTP capability: " + (appObj.http ? "yes (_MACOS_APPS_KNOWN_BROWSERS, 0 forks)" : "no (document/file/terminal app)"),
      ];
      res.stage2Badge = src.toUpperCase();
      return res;
    }

    // Not bound -> inspect collision layers first!
    var col = checkCollisionLayer(cmd);
    if (col) {
      var fallbackCmd = "app-" + cmd;
      var hasFallback = Boolean(model.boundApps[fallbackCmd]);
      var targetDesc = col.reason.slice(col.reason.indexOf(":") + 1);
      return {
        layerHit: col.layer,
        stage1Badge: "PROTECTED",
        stage2Badge: hasFallback ? "FALLBACK READY" : "NATIVE ZSH",
        stage3Badge: "BYPASSED",
        stage1: [
          "COLLISION at layer `" + col.layer + "`: " + col.reason,
          hasFallback
            ? "Recorded in $MACOS_APPS_COLLISIONS[" + cmd + "] -> preserved untouched!"
            : "Shell " + col.layer + " can NEVER be shadowed by zsh-macos-apps.",
        ],
        stage2: [
          "Native `" + cmd + "` executes untouched (" + targetDesc + ")",
          hasFallback
            ? "Non-colliding fallback bound: `" + fallbackCmd + "` -> " + model.boundApps[fallbackCmd].path
            : "Use `macos-apps open <app>` for ad-hoc launching.",
        ],
        stage3: [
          "Plugin dispatcher skipped: native Zsh resolution handles `" + cmd + "` directly",
          hasFallback ? "Try clicking or typing `" + fallbackCmd + "` to launch the GUI app safely." : "No wrapper attached.",
        ],
        argv: [targetDesc].concat(args),
        exitCode: 0,
        stdout: "# Protected! Native `" + cmd + "` (" + col.reason + ") runs untouched.\n" +
          (hasFallback ? "# To launch the macOS GUI app instead, run: " + fallbackCmd : "# Reserved words and builtins are immutable."),
        note: hasFallback
          ? "5-layer collision guard saved `" + cmd + "` (" + col.reason + ") from silent shadowing and exposed `" + fallbackCmd + "`."
          : "Zsh reserved words and builtins are strictly immutable even under `ZSH_MACOS_APPS_ALLOW_SHADOW=1`.",
      };
    }

    // Check if it is an installed app not bound due to MAP_INSTALLED=0 or map-only
    var unmapped = findCatalogApp(cmd);
    if (unmapped && !model.defaultMap[unmapped.slug]) {
      return {
        layerHit: null,
        stage1Badge: "UNBOUND",
        stage2Badge: "MAP=" + simState.mapInstalled.toUpperCase(),
        stage3Badge: "EXIT 127",
        stage1: [
          "5-layer check: `" + cmd + "` is free, but third-party command binding is disabled",
          "Current mode: ZSH_MACOS_APPS_MAP_INSTALLED=" + simState.mapInstalled,
        ],
        stage2: [
          "Bundle exists at: " + unmapped.path,
          simState.mapInstalled === "map-only"
            ? "Present in $MACOS_INSTALLED_APPS[" + unmapped.slug + "], not bound as global command (map-only)"
            : "Not scanned into $MACOS_INSTALLED_APPS while MAP_INSTALLED=0",
        ],
        stage3: [
          "Enable `ZSH_MACOS_APPS_MAP_INSTALLED=1` (click `MAP=1` above) or run `macos-apps open " + cmd + "`",
        ],
        argv: [cmd].concat(args),
        exitCode: 127,
        stdout: "zsh: command not found: " + cmd + "\n# Tip: switch simulator to MAP=1 or run: macos-apps open " + cmd + (args.length ? " " + args.join(" ") : ""),
        note: "Third-party app commands are strictly opt-in via `ZSH_MACOS_APPS_MAP_INSTALLED=1`.",
      };
    }

    return {
      layerHit: null,
      stage1Badge: "MISS",
      stage2Badge: "UNKNOWN",
      stage3Badge: "EXIT 127",
      stage1: ["`" + cmd + "` is neither a Zsh/POSIX command nor a mapped macOS app in this sandbox."],
      stage2: ["Run `macos-apps list --all` to inspect all simulated default and installed apps."],
      stage3: ["Try `safari example.com`, `finder -R .`, `app-mail`, or `macos-apps doctor`."],
      argv: [cmd].concat(args),
      exitCode: 127,
      stdout: "zsh: command not found: " + cmd,
      note: "Unknown command in simulated environment. Click any scenario chip or run `macos-apps list --all`.",
    };
  }

  /* ------------------------------------------------------------------------
   * Render Simulator Output to DOM
   * ------------------------------------------------------------------------ */
  var FIVE_LAYERS = ["resword", "builtin", "alias", "function", "command"];

  function renderSimulation(rawCmd) {
    var result = simulateCommand(rawCmd);

    // Sync active chip highlighting
    var chips = document.querySelectorAll("[data-cmd]");
    for (var c = 0; c < chips.length; c++) {
      var isMatch = chips[c].getAttribute("data-cmd") === rawCmd.trim();
      chips[c].setAttribute("aria-pressed", isMatch ? "true" : "false");
    }

    // Stage badges
    document.getElementById("stage1-badge").textContent = result.stage1Badge;
    document.getElementById("stage2-badge").textContent = result.stage2Badge;
    document.getElementById("stage3-badge").textContent = result.stage3Badge;

    // 5-layer strip
    var layerWrap = document.getElementById("stage1-layers");
    clearEl(layerWrap);
    for (var l = 0; l < FIVE_LAYERS.length; l++) {
      var lname = FIVE_LAYERS[l];
      var hit = result.layerHit === lname;
      var cell = makeEl(
        "span",
        "layer-cell" + (hit ? " layer-cell--hit" : ""),
        (l + 1) + ":" + lname + (hit ? " [HIT]" : "")
      );
      layerWrap.appendChild(cell);
    }

    function fillList(id, items) {
      var ul = document.getElementById(id);
      clearEl(ul);
      for (var i = 0; i < items.length; i++) {
        var li = document.createElement("li");
        li.appendChild(document.createTextNode("\u25b8 "));
        appendInlineCode(li, items[i]);
        ul.appendChild(li);
      }
    }

    fillList("stage1-list", result.stage1);
    fillList("stage2-list", result.stage2);
    fillList("stage3-list", result.stage3);

    // Exit badge
    var exitBadge = document.getElementById("sim-exit-badge");
    exitBadge.textContent = "EXIT " + result.exitCode;
    exitBadge.className = result.exitCode === 0 ? "tag tag--inv" : "tag";

    // Argv tokens
    var argvRow = document.getElementById("sim-argv-row");
    clearEl(argvRow);
    for (var a = 0; a < result.argv.length; a++) {
      var box = makeEl("div", "argv-cell");
      box.appendChild(makeEl("span", "argv-cell__idx", "argv[" + a + "]"));
      var valSpan = makeEl("span", "argv-cell__val");
      appendPathAwareText(valSpan, result.argv[a]);
      box.appendChild(valSpan);
      argvRow.appendChild(box);
    }

    document.getElementById("sim-stdout").textContent = result.stdout;
    var simNoteEl = document.getElementById("sim-note");
    clearEl(simNoteEl);
    appendInlineCode(simNoteEl, result.note);
    simState.lastCopyText = result.stdout;
  }

  /* ------------------------------------------------------------------------
   * Why Naive Aliases Break — Side-by-Side Traces
   * ------------------------------------------------------------------------ */
  var DIFF_CASES = {
    "bare-domain": {
      naiveTitle: "NAIVE: alias safari='open -a Safari'",
      naiveBadge: "EXIT 1 \u00b7 CRASH",
      naiveCode: [
        "% alias safari='open -a Safari'",
        "% safari example.com",
        "The file ~/projects/example.com does not exist.",
        "# exit 1",
        "",
        "% safari :5173",
        "The file ~/projects/:5173 does not exist.",
        "# exit 1",
      ].join("\n"),
      naiveNote: "/usr/bin/open treats any argument without an explicit scheme (`https://`, `http://`) as a local filesystem path and immediately errors out.",
      pluginTitle: "ZSH-MACOS-APPS: ZERO-FORK NORMALIZER",
      pluginBadge: "EXIT 0 \u00b7 NORMALIZED",
      pluginCode: [
        "% safari --print-cmd example.com",
        "/usr/bin/open -a /System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app https://example.com",
        "",
        "% safari --print-cmd :5173",
        "/usr/bin/open -a /System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app http://localhost:5173",
        "# exit 0 (local files & doc extensions still take precedence!)",
      ].join("\n"),
      pluginNote: "HTTP-capable apps automatically normalize bare domains, localhost:port, :port, LAN host:port, IPv4, and [::1] while preserving local files and document extensions.",
    },
    "url-glob": {
      naiveTitle: "NAIVE: UNQUOTED QUERY & IPV6",
      naiveBadge: "EXIT 1 \u00b7 ZSH GLOB ERROR",
      naiveCode: [
        "% safari example.com/search?q=zsh",
        "zsh: no matches found: example.com/search?q=zsh",
        "# exit 1",
        "",
        "% safari [::1]:8080",
        "zsh: no matches found: [::1]:8080",
        "# exit 1",
      ].join("\n"),
      naiveNote: "Zsh treats `?` and `[...]` as filename glob operators before the command even runs, aborting the line before /usr/bin/open ever sees your URL.",
      pluginTitle: "ZSH-MACOS-APPS: NOGLOB + SAFE WILDCARDS",
      pluginBadge: "EXIT 0 \u00b7 HARDENED",
      pluginCode: [
        "% safari --print-cmd -g example.com/search?q=zsh",
        "/usr/bin/open -g -a .../Safari.app 'https://example.com/search?q=zsh'",
        "",
        "% safari --print-cmd '*(e:echo pwned:)'",
        "/usr/bin/open -a .../Safari.app '*(e:echo pwned:)'",
        "# local `safari *.html` still expands safely with `no_bare_glob_qual`",
      ].join("\n"),
      pluginNote: "Browsers get `alias safari='noglob safari'` automatically, while local file globs (`*.html`) expand inside an isolated `no_bare_glob_qual` sandbox with zero ACE.",
    },
    "collisions": {
      naiveTitle: "NAIVE: UNCHECKED GLOBAL ALIASES",
      naiveBadge: "SHADOWED \u00b7 SILENT BUG",
      naiveCode: [
        "% alias mail='open -a Mail'",
        "% alias music='open -a Music'",
        "% mail -s 'cron alert' ops@example.com < report.txt",
        "# Launches Mail.app GUI with bogus flags! /usr/bin/mail is dead.",
        "",
        "% music pause",
        "# Destroys Oh My Zsh `macos` plugin `music` controller function.",
      ].join("\n"),
      naiveNote: "Unchecked aliases silently overwrite POSIX binaries (`/usr/bin/mail`, `/usr/bin/calendar`, `/usr/bin/shortcuts`), OMZ functions (`music`), and Homebrew CLIs (`firefox`, `vlc`).",
      pluginTitle: "ZSH-MACOS-APPS: 5-LAYER COLLISION GUARD",
      pluginBadge: "EXIT 0 \u00b7 PRESERVED",
      pluginCode: [
        "% whence -w mail music",
        "mail: command    # /usr/bin/mail untouched",
        "music: function  # Oh My Zsh macos plugin untouched",
        "",
        "% app-mail --print-cmd",
        "/usr/bin/open -a /System/Applications/Mail.app",
        "% macos-apps list --collisions  # full audit log",
      ].join("\n"),
      pluginNote: "Inspects `$reswords`, `$builtins`, `$aliases`, `$functions`, and `$commands` via `zsh/parameter`, leaves existing commands intact, and binds `app-*` fallbacks.",
    },
    "cryptex": {
      naiveTitle: "NAIVE: /Applications/*.app GLOB",
      naiveBadge: "MISCLASSIFIED \u00b7 DRIFT",
      naiveCode: [
        "# macOS 13+ Ventura -> current:",
        "% ls -l /Applications/Safari.app",
        "/Applications/Safari.app -> /System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app",
        "",
        "# Naive scan either:",
        "# 1. Skips symlinks (`*.app(/)`) -> Safari disappears, OR",
        "# 2. Classifies Safari under third-party installed apps (wrong!).",
      ].join("\n"),
      naiveNote: "Safari moved to Cryptex symlinks in macOS 13+ while remaining a real bundle directory on macOS 10.15\u201312 Monterey. Naive directory globs duplicate or misclassify it.",
      pluginTitle: "ZSH-MACOS-APPS: :A + MONTEREY GUARD",
      pluginBadge: "EXIT 0 \u00b7 CANONICAL",
      pluginCode: [
        "# Pure-Zsh `(N-/)` discovers real + symlinked bundles & resolves `:A`",
        "% macos-apps which safari",
        "Application: Safari",
        "Bundle Path: /System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app",
        "Category:    default   # ALWAYS $MACOS_DEFAULT_APPS (10.15-12 & 13+)",
        "Commands:    safari",
      ].join("\n"),
      pluginNote: "Canonicalizes via `:A`, deduplicates targets, classifies both Cryptex and Monterey `Safari.app` strictly under `$MACOS_DEFAULT_APPS`, and bridges `system-settings` \u2194 `system-preferences`.",
    },
  };

  function renderDiffCase(caseId) {
    var data = DIFF_CASES[caseId] || DIFF_CASES["bare-domain"];
    var btns = document.querySelectorAll("[data-diff-case]");
    for (var i = 0; i < btns.length; i++) {
      btns[i].setAttribute("aria-pressed", btns[i].getAttribute("data-diff-case") === caseId ? "true" : "false");
    }
    document.getElementById("diff-naive-title").textContent = data.naiveTitle;
    document.getElementById("diff-naive-badge").textContent = data.naiveBadge;
    document.getElementById("diff-naive-code").textContent = data.naiveCode;
    var naiveNoteEl = document.getElementById("diff-naive-note");
    clearEl(naiveNoteEl);
    appendInlineCode(naiveNoteEl, data.naiveNote);
    document.getElementById("diff-plugin-title").textContent = data.pluginTitle;
    document.getElementById("diff-plugin-badge").textContent = data.pluginBadge;
    document.getElementById("diff-plugin-code").textContent = data.pluginCode;
    var pluginNoteEl = document.getElementById("diff-plugin-note");
    clearEl(pluginNoteEl);
    appendInlineCode(pluginNoteEl, data.pluginNote);
  }

  /* ------------------------------------------------------------------------
   * Interactive .zshrc Configurator
   * ------------------------------------------------------------------------ */
  function buildZshrcSnippet(state) {
    var lines = [
      "# zsh-macos-apps configuration (place BEFORE sourcing Oh My Zsh / plugin)",
      "ZSH_MACOS_APPS_MAP_INSTALLED=" + state.mapInstalled,
    ];
    if (state.noglob !== "browsers") {
      lines.push("ZSH_MACOS_APPS_NOGLOB=" + state.noglob);
    }
    if (state.deferInit === "1") {
      lines.push("ZSH_MACOS_APPS_DEFER_INIT=1");
    }
    if (state.mapFile === "xdg" && state.mapInstalled !== "0") {
      lines.push('ZSH_MACOS_APPS_MAP_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/zsh-macos-apps/installed-apps.zsh"');
    }
    if (state.customMap.length > 0) {
      lines.push("typeset -gA ZSH_MACOS_APPS_MAP=(");
      for (var i = 0; i < state.customMap.length; i++) {
        var c = state.customMap[i];
        lines.push("  [" + c.cmd + ']="' + c.app + '"');
      }
      lines.push(")");
    }
    return lines.join("\n");
  }

  function renderConfigurator() {
    // Sync segmented toggle states
    var cfgBtns = document.querySelectorAll("[data-cfg]");
    for (var i = 0; i < cfgBtns.length; i++) {
      var key = cfgBtns[i].getAttribute("data-cfg");
      var val = cfgBtns[i].getAttribute("data-val");
      cfgBtns[i].setAttribute("aria-pressed", cfgState[key] === val ? "true" : "false");
    }

    // Sync preset custom chips
    var presetBtns = document.querySelectorAll("[data-preset-cmd]");
    for (var p = 0; p < presetBtns.length; p++) {
      var pCmd = presetBtns[p].getAttribute("data-preset-cmd");
      var active = cfgState.customMap.some(function (m) { return m.cmd === pCmd; });
      presetBtns[p].setAttribute("aria-pressed", active ? "true" : "false");
    }

    // Render removable active custom map pills
    var activeWrap = document.getElementById("cfg-custom-active");
    clearEl(activeWrap);
    for (var cm = 0; cm < cfgState.customMap.length; cm++) {
      (function (entry) {
        var btn = makeEl("button", "z-btn z-btn--sm z-btn--invert", entry.cmd + " \u2192 " + entry.app + " [\u00d7]");
        btn.type = "button";
        btn.title = "Remove custom mapping " + entry.cmd;
        btn.addEventListener("click", function () {
          cfgState.customMap = cfgState.customMap.filter(function (m) { return m.cmd !== entry.cmd; });
          renderConfigurator();
        });
        activeWrap.appendChild(btn);
      })(cfgState.customMap[cm]);
    }

    // Generated ~/.zshrc snippet
    var snippet = buildZshrcSnippet(cfgState);
    document.getElementById("cfg-zshrc-code").textContent = snippet;

    // Live $MACOS_INSTALLED_APPS vs $MACOS_APPS preview
    var model = buildRuntimeModel(cfgState);
    var instKeys = Object.keys(model.installedMap).sort();
    var boundKeys = Object.keys(model.boundApps).sort();

    document.getElementById("cfg-installed-count").textContent = instKeys.length + " ENTRIES";
    document.getElementById("cfg-bound-count").textContent = boundKeys.length + " CMDS";

    var instList = document.getElementById("cfg-installed-list");
    clearEl(instList);
    if (instKeys.length === 0) {
      var emptyLi = makeEl("li", "");
      emptyLi.appendChild(makeEl("span", "", "(empty \u2014 set MAP_INSTALLED=1 or map-only)"));
      instList.appendChild(emptyLi);
    } else {
      for (var ik = 0; ik < instKeys.length; ik++) {
        var slug = instKeys[ik];
        var item = model.installedMap[slug];
        var li = makeEl("li");
        li.appendChild(makeEl("strong", "", slug));
        li.appendChild(makeEl("span", "tag", item.http ? "HTTP" : "APP"));
        var ipath = makeEl("span", "map-path");
        appendPathAwareText(ipath, item.path);
        li.appendChild(ipath);
        instList.appendChild(li);
      }
    }

    var boundList = document.getElementById("cfg-bound-list");
    clearEl(boundList);
    for (var bk = 0; bk < boundKeys.length; bk++) {
      var bcmd = boundKeys[bk];
      var bapp = model.boundApps[bcmd];
      var bsrc = model.boundSource[bcmd];
      var hasNg = Boolean(model.noglobAliases[bcmd]);
      var bli = makeEl("li");
      bli.appendChild(makeEl("strong", "", bcmd));
      var badges = makeEl("span", "z-btn-row");
      badges.appendChild(makeEl("span", bsrc === "custom" ? "tag tag--inv" : "tag", bsrc));
      if (hasNg) badges.appendChild(makeEl("span", "tag", "noglob"));
      bli.appendChild(badges);
      var bpath = makeEl("span", "map-path");
      appendPathAwareText(bpath, bapp.path);
      bli.appendChild(bpath);
      boundList.appendChild(bli);
    }
  }

  /* ------------------------------------------------------------------------
   * Phosphor Polarity Switcher & Window Focus Law
   * ------------------------------------------------------------------------ */
  function setPhosphorMode(mode) {
    if (!PHOSPHOR_MODES[mode]) mode = "white";
    document.documentElement.setAttribute("data-mode", mode);
    try {
      localStorage.setItem("zsh-macos-apps-mode", mode);
    } catch (e) {}
    var themeMeta = document.querySelector('meta[name="theme-color"]');
    if (themeMeta && PHOSPHOR_THEME_COLORS[mode]) {
      themeMeta.setAttribute("content", PHOSPHOR_THEME_COLORS[mode]);
    }
    var modeBtns = document.querySelectorAll("[data-set-mode]");
    for (var i = 0; i < modeBtns.length; i++) {
      modeBtns[i].setAttribute("aria-pressed", modeBtns[i].getAttribute("data-set-mode") === mode ? "true" : "false");
    }
    var dockReadout = document.getElementById("dock-polarity");
    if (dockReadout) dockReadout.textContent = PHOSPHOR_MODES[mode];
  }

  function initWindowFocus() {
    var wins = Array.prototype.slice.call(document.querySelectorAll(".z-win"));
    function focusWin(target) {
      for (var i = 0; i < wins.length; i++) {
        wins[i].setAttribute("data-focused", wins[i] === target ? "true" : "false");
      }
    }
    for (var i = 0; i < wins.length; i++) {
      (function (w) {
        w.addEventListener("mousedown", function () { focusWin(w); });
        w.addEventListener("focusin", function () { focusWin(w); });
      })(wins[i]);
    }
  }

  /* ------------------------------------------------------------------------
   * Quickstart Install Tabs (Accessible ARIA Tablist + Arrow Navigation)
   * ------------------------------------------------------------------------ */
  function initInstallTabs() {
    var tabs = Array.prototype.slice.call(document.querySelectorAll("[data-install-tab]"));
    function activateTab(tab, moveFocus) {
      var targetKey = tab.getAttribute("data-install-tab");
      for (var i = 0; i < tabs.length; i++) {
        var t = tabs[i];
        var isSel = t === tab;
        t.setAttribute("aria-selected", isSel ? "true" : "false");
        t.setAttribute("tabindex", isSel ? "0" : "-1");
        var panelId = t.getAttribute("aria-controls");
        var panel = document.getElementById(panelId);
        if (panel) panel.hidden = !isSel;
      }
      if (moveFocus) tab.focus();
      return targetKey;
    }

    for (var i = 0; i < tabs.length; i++) {
      (function (idx) {
        tabs[idx].addEventListener("click", function () {
          activateTab(tabs[idx], false);
        });
        tabs[idx].addEventListener("keydown", function (ev) {
          var nextIdx = -1;
          if (ev.key === "ArrowRight") nextIdx = (idx + 1) % tabs.length;
          else if (ev.key === "ArrowLeft") nextIdx = (idx - 1 + tabs.length) % tabs.length;
          else if (ev.key === "Home") nextIdx = 0;
          else if (ev.key === "End") nextIdx = tabs.length - 1;
          if (nextIdx !== -1) {
            ev.preventDefault();
            activateTab(tabs[nextIdx], true);
          }
        });
      })(i);
    }

    var copyBtns = document.querySelectorAll("[data-copy-target]");
    for (var c = 0; c < copyBtns.length; c++) {
      (function (btn) {
        btn.addEventListener("click", function () {
          var codeEl = document.getElementById(btn.getAttribute("data-copy-target"));
          if (codeEl) copyText(codeEl.textContent, btn);
        });
      })(copyBtns[c]);
    }
  }

  /* ------------------------------------------------------------------------
   * Bootstrap Everything on DOMContentLoaded
   * ------------------------------------------------------------------------ */
  function init() {
    // 1. Phosphor mode switcher
    var initialMode = document.documentElement.getAttribute("data-mode") || "white";
    setPhosphorMode(initialMode);
    var modeBtns = document.querySelectorAll("[data-set-mode]");
    for (var m = 0; m < modeBtns.length; m++) {
      (function (btn) {
        btn.addEventListener("click", function () {
          setPhosphorMode(btn.getAttribute("data-set-mode"));
        });
      })(modeBtns[m]);
    }

    // 2. Window focus manager
    initWindowFocus();

    // 3. Dispatch Simulator
    var simForm = document.getElementById("sim-form");
    var simInput = document.getElementById("sim-input");
    var simClear = document.getElementById("sim-clear");
    var simCopy = document.getElementById("sim-copy");

    function updateSimBadges() {
      document.getElementById("sim-mapmode-badge").textContent = simState.mapInstalled;
      document.getElementById("sim-noglob-badge").textContent = simState.noglob;
      var smBtns = document.querySelectorAll("[data-sim-mode]");
      for (var s = 0; s < smBtns.length; s++) {
        smBtns[s].setAttribute("aria-pressed", smBtns[s].getAttribute("data-sim-mode") === simState.mapInstalled ? "true" : "false");
      }
    }

    function executeSim(cmd, pushHist) {
      simInput.value = cmd;
      if (pushHist && cmd.trim()) {
        if (simState.history[simState.history.length - 1] !== cmd.trim()) {
          simState.history.push(cmd.trim());
        }
        simState.histIdx = simState.history.length;
      }
      renderSimulation(cmd);
    }

    simForm.addEventListener("submit", function (ev) {
      ev.preventDefault();
      executeSim(simInput.value, true);
    });

    simInput.addEventListener("keydown", function (ev) {
      if (ev.key === "ArrowUp" && simState.history.length > 0) {
        ev.preventDefault();
        simState.histIdx = Math.max(0, simState.histIdx - 1);
        simInput.value = simState.history[simState.histIdx];
      } else if (ev.key === "ArrowDown" && simState.history.length > 0) {
        ev.preventDefault();
        simState.histIdx = Math.min(simState.history.length, simState.histIdx + 1);
        simInput.value = simState.histIdx < simState.history.length ? simState.history[simState.histIdx] : "";
      }
    });

    simClear.addEventListener("click", function () {
      simState.mapInstalled = "1";
      simState.noglob = "browsers";
      simState.customMap = [];
      updateSimBadges();
      executeSim("safari example.com", false);
    });

    simCopy.addEventListener("click", function () {
      copyText(simState.lastCopyText, simCopy);
    });

    var simModeBtns = document.querySelectorAll("[data-sim-mode]");
    for (var sm = 0; sm < simModeBtns.length; sm++) {
      (function (btn) {
        btn.addEventListener("click", function () {
          simState.mapInstalled = btn.getAttribute("data-sim-mode");
          updateSimBadges();
          renderSimulation(simInput.value);
        });
      })(simModeBtns[sm]);
    }

    var scenarioChips = document.querySelectorAll("[data-cmd]");
    for (var sc = 0; sc < scenarioChips.length; sc++) {
      (function (chip) {
        chip.addEventListener("click", function () {
          executeSim(chip.getAttribute("data-cmd"), true);
        });
      })(scenarioChips[sc]);
    }

    updateSimBadges();
    executeSim("safari example.com", true);

    // 4. Why Naive Aliases Break traces
    var diffBtns = document.querySelectorAll("[data-diff-case]");
    for (var d = 0; d < diffBtns.length; d++) {
      (function (btn) {
        btn.addEventListener("click", function () {
          renderDiffCase(btn.getAttribute("data-diff-case"));
        });
      })(diffBtns[d]);
    }
    renderDiffCase("bare-domain");

    // 5. Interactive .zshrc Configurator
    var cfgBtns = document.querySelectorAll("[data-cfg]");
    for (var cg = 0; cg < cfgBtns.length; cg++) {
      (function (btn) {
        btn.addEventListener("click", function () {
          cfgState[btn.getAttribute("data-cfg")] = btn.getAttribute("data-val");
          renderConfigurator();
        });
      })(cfgBtns[cg]);
    }

    var presetBtns = document.querySelectorAll("[data-preset-cmd]");
    for (var pr = 0; pr < presetBtns.length; pr++) {
      (function (btn) {
        btn.addEventListener("click", function () {
          var pCmd = btn.getAttribute("data-preset-cmd");
          var pApp = btn.getAttribute("data-preset-app");
          var exists = cfgState.customMap.some(function (m) { return m.cmd === pCmd; });
          if (exists) {
            cfgState.customMap = cfgState.customMap.filter(function (m) { return m.cmd !== pCmd; });
          } else {
            cfgState.customMap.push({ cmd: pCmd, app: pApp });
          }
          renderConfigurator();
        });
      })(presetBtns[pr]);
    }

    var customForm = document.getElementById("cfg-custom-form");
    var customKeyInput = document.getElementById("cfg-custom-key");
    var customTargetSelect = document.getElementById("cfg-custom-target");
    var customErr = document.getElementById("cfg-custom-err");

    customForm.addEventListener("submit", function (ev) {
      ev.preventDefault();
      var rawKey = customKeyInput.value.trim().toLowerCase();
      var targetApp = customTargetSelect.value;
      customErr.hidden = true;

      if (!rawKey) {
        clearEl(customErr);
        appendInlineCode(customErr, "Enter a command name (e.g. `code-app`).");
        customErr.hidden = false;
        return;
      }
      if (!isValidKey(rawKey) || rawKey === "macos-apps") {
        clearEl(customErr);
        appendInlineCode(customErr, "Rejected `" + rawKey + "`: must match `[a-z0-9][a-z0-9_-]*` with >=1 letter (cannot be `macos-apps`).");
        customErr.hidden = false;
        return;
      }
      if (ZSH_RESWORDS[rawKey] || ZSH_BUILTINS[rawKey]) {
        clearEl(customErr);
        appendInlineCode(customErr, "Rejected `" + rawKey + "`: Zsh reserved words & shell builtins can NEVER be shadowed.");
        customErr.hidden = false;
        return;
      }

      var replaced = false;
      for (var i = 0; i < cfgState.customMap.length; i++) {
        if (cfgState.customMap[i].cmd === rawKey) {
          cfgState.customMap[i].app = targetApp;
          replaced = true;
          break;
        }
      }
      if (!replaced) {
        cfgState.customMap.push({ cmd: rawKey, app: targetApp });
      }
      customKeyInput.value = "";
      renderConfigurator();
    });

    document.getElementById("cfg-copy").addEventListener("click", function (ev) {
      copyText(buildZshrcSnippet(cfgState), ev.currentTarget);
    });

    document.getElementById("cfg-sync-sim").addEventListener("click", function (ev) {
      simState.mapInstalled = cfgState.mapInstalled;
      simState.noglob = cfgState.noglob;
      simState.customMap = cfgState.customMap.slice();
      updateSimBadges();
      renderSimulation(simInput.value);
      var btn = ev.currentTarget;
      var orig = btn.textContent;
      btn.textContent = "[synced to simulator]";
      window.setTimeout(function () { btn.textContent = orig; }, 1200);
    });

    document.getElementById("cfg-reset").addEventListener("click", function () {
      cfgState.mapInstalled = "1";
      cfgState.noglob = "browsers";
      cfgState.deferInit = "0";
      cfgState.mapFile = "0";
      cfgState.customMap = [{ cmd: "gchrome", app: "Google Chrome" }];
      customErr.hidden = true;
      renderConfigurator();
    });

    renderConfigurator();

    // 6. Install Tabs
    initInstallTabs();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
