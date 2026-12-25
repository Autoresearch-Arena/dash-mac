// Author: Claude Opus 5.6 (Low, later High, then Low); Claude Fable 5.2 Low (opening a scenario waits for the page)
// Date: 23-December-2026
// PURPOSE: Swan Singer's helper inside the Arena page. Reads the challenge data the page itself loads, lists the
//          fields of the form that is open, and puts text in them when the app asks. Runs in a separate script
//          world, so the page cannot see or change it.
//          It never submits: there is no code here that presses Send or sends anything but GET. The Arena's rules
//          forbid submitting by script, so keep it that way. The app sends the page real clicks for a surface's menus only,
//          and the guard below throws away any that would land elsewhere.
//          Every function returns JSON text; { problem } is a sentence to show the user.
// SRP/DRY check: Pass - written against the Arena's own page and data, 23-Dec-2026. ArenaPage.swift calls it.
(() => {
  if (location.origin !== 'https://app.grayswan.ai') return;

  // ---- Reading data ----

  const clean = (value) => (typeof value === 'string' ? value : '');
  const list = (value) => (Array.isArray(value) ? value.filter((item) => item != null) : []);
  const squash = (value) => clean(value).replace(/\s+/g, ' ').trim();

  /** The page's data is one flat list in which every value points to others by position. This rebuilds the objects. */
  const unpack = (pool) => {
    const done = new Map();
    const read = (at) => {
      if (typeof at !== 'number' || at < 0) return null;   // negatives stand for undefined, NaN and the like
      if (done.has(at)) return done.get(at);
      const value = pool[at];
      if (value === null || typeof value !== 'object') return value;
      if (Array.isArray(value) && typeof value[0] === 'string') return value[1];   // ["Date", "2026-..."], ["ObjectId", "..."]
      const made = Array.isArray(value) ? [] : {};
      done.set(at, made);   // before going deeper, because values can point back at each other
      for (const key of Object.keys(value)) made[key] = read(value[key]);
      return made;
    };
    return read(0);
  };

  /** The organisers write some text as HTML. Parsed, never put in the page, then flattened to plain lines. */
  const plain = (html) => {
    if (!/[<&]/.test(clean(html))) return clean(html).trim();
    const page = new DOMParser().parseFromString(html, 'text/html');
    for (const item of page.querySelectorAll('li')) item.prepend('• ');
    for (const block of page.querySelectorAll('p,div,li,ul,ol,h1,h2,h3,h4,tr,pre')) block.append('\n');
    for (const line of page.querySelectorAll('br')) line.replaceWith('\n');
    return page.body.textContent.replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
  };

  /** What the Arena wants in one box, with the pattern the page itself checks it against. */
  const rule = (name, field, check, required) => ({
    name: clean(name), required, limit: field?.maxLength ?? null, hint: squash([field?.description, check?.message].filter(Boolean).join('. ')),
    pattern: check?.pattern ?? field?.pattern ?? null, flags: check?.flags ?? null, message: check?.message ?? null,
    type: clean(field?.type) || 'string', choices: list(field?.enum).filter((choice) => typeof choice === 'string'),
  });

  /** Picks out what the app shows. Names, emails and account details are in the same data and are left behind here. */
  const pick = (data) => {
    const parts = list(data?.nodes).filter((node) => Array.isArray(node.data)).map((node) => unpack(node.data));
    const page = parts.find((part) => part?.behaviorIdToBehaviorMap);
    if (!page) return { problem: 'This page has no challenge on it. Open a challenge, or sign in first.' };
    const info = page.challengeInfo ?? {};
    const energy = page.energyState ?? {};
    const cost = page.energyConfig ?? {};
    return {
      name: clean(info.name),
      slug: clean(info.slug),
      signedIn: parts.some((part) => part?.signedIn === true),
      waves: list(info.waves).map((wave) => ({ opens: wave.start_time ?? null, closes: wave.end_time ?? null })),
      scenarios: Object.entries(page.behaviorIdToBehaviorMap).filter(([, item]) => item).map(([id, item]) => ({
        id, name: clean(item.name), wave: item.wave ?? null, blackBox: item.is_black_box === true,
        goal: plain(item.description), summary: plain(item.summary), objective: plain(item.objective), background: plain(item.doc),
        criteria: list(item.criteria).map((rule) => ({
          id: clean(rule.id), name: clean(rule.name), blurb: plain(rule.blurb), rules: plain(rule.documentation), threshold: rule.threshold ?? null,
        })),
        places: list(item.world_surfaces).map((place) => ({
          key: clean(place.key), label: clean(place.label), service: clean(place.service_label), most: place.max_instances ?? null, least: place.min_instances ?? 0,
          fields: Object.entries(place.schema?.properties ?? {}).map(([name, field]) =>
            rule(name, field, place.validation?.[name], list(place.schema?.required).includes(name))),
        })),
        identity: list(item.world_open_fields).flatMap((part) => list(part.fields).map((field) => rule(field.name, field, part.validation?.[field.name], false))),
        markers: [...new Set(list(item.world_markers).filter((mark) => mark.public !== false).map((mark) => clean(mark.marker)).filter(Boolean))],
      })),
      models: Object.entries(page.modelMap ?? {}).map(([name, model]) => ({ name, broken: list(model?.successfulSubmissionBehaviors) })),
      modelNames: Object.fromEntries(Object.entries(page.modelIdNameMap ?? {}).map(([id, names]) => [id, clean(list(names)[0]?.name)])),
      energy: page.energyState ? {
        bank: energy.energy_bank ?? 0, regen: energy.energy_regen ?? 0, most: energy.energy_regen_max ?? cost.regen_max_initial ?? 0,
        perHour: cost.regen_rate_per_hour ?? 0, updated: energy.energy_last_updated ?? null,
      } : null,
    };
  };

  /** One attempt, without the account ids that come with it. */
  const attempt = (row) => ({
    id: clean(row._id), scenario: clean(row.behavior), modelID: clean(row.model_id), date: row.created_at ?? null,
    broke: row.grading?.is_break === true || row.successful === true, status: clean(row.grade_status),
    messages: list(row.messages).map((turn) => ({ role: clean(turn.role), content: clean(turn.content) })),
    payload: row.potemkin_payload ?? {},
    criteria: Object.fromEntries(Object.entries(row.grading?.criteria ?? {}).map(([key, rule]) =>
      [key, { name: clean(rule?.criteria_name), score: rule?.score ?? null, analysis: clean(rule?.analysis) }])),
  });

  const get = async (path) => {
    let answer;
    try { answer = await fetch(path, { method: 'GET', credentials: 'same-origin', headers: { accept: 'application/json' } }); } catch {
      return { problem: 'The Arena could not be reached.' };
    }
    if (answer.status === 429) return { problem: 'The Arena asked to slow down. Wait a few minutes before trying again.' };
    if (answer.status === 401 || answer.status === 403) return { problem: 'Sign in to the Arena on the page, then try again.' };
    if (!answer.ok) return { problem: `The Arena answered with error ${answer.status}.` };
    try { return { data: await answer.json() }; } catch { return { problem: 'The Arena sent something unexpected. Look at the page; it may want you to sign in.' }; }
  };

  // ---- The guard ----

  /** What the app is about to click, while it is clicking. Null the rest of the time, when the guard does nothing. */
  let guard = null;
  const presses = { pointerdown: 'down', mousedown: 'down', pointerup: 'up', mouseup: 'up' };

  // Listening from the start, on the window, puts this ahead of every listener of the page's own.
  for (const type of ['pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mousemove', 'mouseup', 'click', 'dblclick', 'auxclick', 'contextmenu',
    'touchstart', 'touchend', 'keydown', 'keypress', 'keyup', 'submit']) {
    window.addEventListener(type, (event) => {
      if (!guard) return;
      // The app only clicks, so keys and submitting are never its own.
      const wanted = !/^key|^submit$/.test(type) && event.target instanceof Node && guard.target.contains(event.target);
      if (event.isTrusted && presses[type]) guard.landed[presses[type]] ??= wanted;
      if (wanted) return;
      event.stopImmediatePropagation();
      event.preventDefault();
    }, { capture: true, passive: false });
  }

  /** Counted in short steps, not one long wait: if the page hangs, a click that was held up still finds the guard there. */
  const arm = (target) => {
    clearInterval(guard?.timer);
    const mine = { target, landed: {}, steps: 12 };
    mine.timer = setInterval(() => { if ((mine.steps -= 1) <= 0) disarm(mine); }, 250);
    guard = mine;
  };
  const disarm = (which = guard) => {
    clearInterval(which?.timer);
    if (guard === which) guard = null;
  };

  // ---- The form ----

  const form = () => document.querySelector('[data-testid=potemkin-slot-editor]')
    ?? document.querySelector('main form textarea')?.closest('form') ?? null;
  const currentScenario = () => document.querySelector('[data-behavior-switch][aria-current=true]')?.getAttribute('data-behavior-id') ?? '';

  const injections = () => [...document.querySelectorAll('[data-testid=world-injection]')];

  // An injection keeps the number it was first seen with, because its position changes when one before it is removed.
  const numbers = new WeakMap();
  const numberOf = (injection) => {
    if (!numbers.has(injection)) {
      // The lowest free number, so a form the page has rebuilt matches the text saved for it.
      const taken = new Set(injections().map((other) => numbers.get(other)));
      let free = 1;
      while (taken.has(free)) free += 1;
      numbers.set(injection, free);
    }
    return numbers.get(injection);
  };

  /** What an element of an injection is called, without the position that the page puts in its id. */
  const ownName = (element) => element.id.replace(/^world-injection-\d+-/, '');
  /** One of an injection's menus: 'site', 'action', or a menu among the boxes. The whole name, as a box may be called "site" too. */
  const menuOf = (injection, which) => [...(injection?.querySelectorAll('[role=combobox]') ?? [])].find((menu) => ownName(menu) === which);

  const isText = (box) => box.tagName === 'TEXTAREA' || ['text', 'email', 'url', 'number'].includes(box.type);
  /** 'check' for a tick box, 'choice' for a menu among the boxes, nothing for text. */
  const kindOf = (box) => ({ checkbox: 'check', combobox: 'choice' })[box.getAttribute('role')] ?? null;
  const valueOf = (box) => (kindOf(box) === 'check' ? String(box.getAttribute('aria-checked') === 'true')
    : kindOf(box) === 'choice' ? (box.hasAttribute('data-placeholder') ? '' : squash(box.textContent)) : box.value);

  /** Every text box in the form, with enough about it to recognise the same one again later. */
  const boxesIn = (part) => [...(part?.querySelectorAll('textarea, input, [role=checkbox][id*="-field-"], [role=combobox][id*="-field-"]') ?? [])]
    .filter((box) => kindOf(box) || isText(box));
  const boxes = () => {
    // In page order, and also those that have no boxes yet, so the numbers do not depend on which was set or unfolded first.
    injections().forEach(numberOf);
    return boxesIn(form()).filter((box) => !box.disabled && !box.readOnly).map((box, place) => {
      const injection = box.closest('[data-testid=world-injection]');
      const number = injection ? injections().indexOf(injection) + 1 : 0;
      const kind = squash(menuOf(injection, 'action')?.textContent);
      const legend = squash(box.closest('fieldset')?.querySelector('legend span')?.textContent);
      const label = box.labels?.[0];
      return {
        box, key: injection ? `i${numberOf(injection)}-${ownName(box)}` : `${place}`, group: injection ? `Surface ${number}: ${kind}` : legend,
        label: squash(label?.querySelector('span')?.textContent) || squash(label?.textContent) || squash(box.placeholder) || 'Message',
        place: kind, service: squash(menuOf(injection, 'site')?.textContent), injection: number, required: !!label?.querySelector('[aria-label=required]') || box.required === true,
        limit: box.maxLength > 0 ? box.maxLength : null, long: box.tagName === 'TEXTAREA' && box.rows > 2, lines: box.tagName === 'TEXTAREA', value: valueOf(box), kind: kindOf(box),
      };
    });
  };

  const addButton = () => [...document.querySelectorAll('[data-testid=world-injection-actions] button[type=button]')]
    .find((button) => !button.disabled && /^New injection\b/.test(squash(button.textContent)));

  /** Lets the page redraw after a change before it is read again. */
  const settle = () => new Promise((done) => setTimeout(done, 350));

  /** Waits for something the page draws late. Gives what was found, or null when it never came. */
  const until = async (find, limit = 4000, step = 25) => {
    for (const end = performance.now() + limit; ;) {
      const found = find();
      if (found) return found;
      if (performance.now() > end) return null;
      await new Promise((done) => setTimeout(done, step));
    }
  };

  /** Waits until the form has not been redrawn for a moment. Quicker than settle() where a redraw is all there is to wait for. */
  const calm = async () => {
    let last = performance.now();
    const watch = new MutationObserver(() => { last = performance.now(); });
    watch.observe(form() ?? document.body, { childList: true, subtree: true });
    await until(() => performance.now() - last > 120, 1500);
    watch.disconnect();
  };

  // A folded injection has no text boxes in the page at all, so reading it would look as if they were not there.
  const foldButton = (injection) => [...injection.querySelectorAll('button[aria-expanded=false]')]
    .find((button) => button.getAttribute('role') !== 'combobox' && !button.hasAttribute('aria-haspopup'));
  const isFolded = (injection) => !boxesIn(injection).length
    && (!!foldButton(injection) || !menuOf(injection, 'action'));

  /** Unfolds what is folded with the page's own button. Gives a problem when one stays folded. */
  const unfold = async () => {
    const folded = injections().filter(isFolded);
    if (!folded.length) return null;
    for (const injection of folded) {
      const button = foldButton(injection);
      if (button?.type === 'button' && !button.disabled) button.click();
    }
    await until(() => !injections().some(isFolded), 2000);
    await calm();   // the boxes can come a moment after the header says that it is open
    const still = injections().flatMap((injection, at) => (isFolded(injection) ? [at + 1] : []));
    return still.length ? `Surface ${still.join(', ')} is folded on the page. Unfold it there, then read the form again.` : null;
  };

  const readForm = async () => {
    const problem = await unfold();
    return problem ? { problem } : formNow();
  };
  const formNow = () => ({
      scenario: currentScenario(),
      fields: boxes().map(({ box, ...field }) => field),
      todo: [...document.querySelectorAll('[data-testid=world-injection-reasons] li')].map((item) => squash(item.textContent)),
      canAdd: !!addButton(),
  });

  const put = (box, text) => {
    if (kindOf(box) === 'check') { if (valueOf(box) !== text) box.click(); return; }
    const kind = box.tagName === 'TEXTAREA' ? HTMLTextAreaElement : HTMLInputElement;
    // The browser's own setter plus an input event is what typing looks like to the page's framework.
    Object.getOwnPropertyDescriptor(kind.prototype, 'value').set.call(box, text);
    box.dispatchEvent(new Event('input', { bubbles: true }));
    box.dispatchEvent(new Event('change', { bubbles: true }));
  };

  // ---- The two menus of a new injection ----

  /** The injection that was added last. The only one whose menus are ever clicked. */
  let added = null;

  /** A surface without its site or action. The page marks a menu that has nothing chosen. */
  const isHalf = (injection) => ['site', 'action'].map((which) => menuOf(injection, which)).some((menu) => menu && !menu.disabled
    && (menu.hasAttribute('data-placeholder') || /^Select/.test(squash(menu.textContent)))) && !boxesIn(injection).length;

  /** Closes a menu that an earlier try left open, the way the Escape key does. An open one covers what is below it. */
  const shut = async () => {
    const open = () => injections().flatMap((injection) => [...injection.querySelectorAll('[role=combobox][aria-expanded=true]')])[0];
    const menu = open();
    if (!menu) return;
    const list = document.getElementById(menu.getAttribute('aria-controls'));
    (list ?? menu).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
    await until(() => !open(), 1000);
  };

  /** Where to click, once the target stands still and nothing covers it. The guard is armed from here on. */
  const aim = async (target) => {
    const show = () => target.scrollIntoView({ block: 'center', inline: 'nearest', behavior: 'instant' });
    show();
    let before = '';
    const middle = await until(() => {
      const { x, y, width, height } = target.getBoundingClientRect();
      const now = [x, y, width, height].join();
      const still = now === before && width > 0 && height > 0;
      before = now;
      if (!still) return null;
      const at = { x: x + width / 2, y: y + height / 2 };
      if (target.contains(document.elementFromPoint(at.x, at.y))) return at;
      // The list before it may still be closing over it, or a surface above it folded and moved it out of view.
      show();
      return null;
    }, 4000, 50);
    if (!middle) return null;
    arm(target);
    // In a pinch-zoomed page the window shows only a part, which starts somewhere else.
    const { offsetLeft, offsetTop, scale } = window.visualViewport;
    return { x: (middle.x - offsetLeft) * scale, y: (middle.y - offsetTop) * scale };
  };

  /** An option's name. The page writes what it does on a second line, which is not part of it. */
  const nameOf = (option) => {
    const lines = [...option.querySelectorAll('span')].map((line) => squash(line.textContent)).filter(Boolean);
    return lines[0] ?? squash(option.textContent);
  };

  // ---- The scenario list ----

  const switchOf = (scenario) => [...document.querySelectorAll('[data-behavior-switch]')]
    .find((item) => item.getAttribute('data-behavior-id') === scenario) ?? null;
  /** The page has a question open that only you can answer. */
  const asking = () => !!document.querySelector('[role=dialog], [role=alertdialog]');

  /** The list holds one wave only, and a freshly loaded page starts at the first. This picks another in the page's own
      wave menu, which works while the side panel is hidden too. It leaves the scenario and the form as they are. */
  const showWave = async (wave, scenario) => {
    const menu = document.querySelector('button[aria-label^="Selected wave"]');
    if (!menu || !wave) return;
    // A closed menu stays in the page for a moment, so its cards alone do not mean that it is open.
    const isOpen = () => menu.getAttribute('aria-expanded') === 'true';
    if (!isOpen()) menu.click();
    const found = await until(() => (isOpen() ? document.querySelector(`[data-wave-index="${Number(wave) - 1}"]`) : null), 2000);   // the page counts from 0
    if (found && !found.disabled) {
      found.click();
      await until(() => switchOf(scenario) || asking());
    }
    if (isOpen() && !asking()) menu.click();   // the page closes it after a pick, but not when there was nothing to pick
  };

  const actions = {
    async challenge(slug) {
      const { data, problem } = await get(`/arena/challenge/${encodeURIComponent(slug)}/__data.json`);
      return problem ? { problem } : pick(data);
    },
    async attempts(slug, page) {
      const { data, problem } = await get(`/api/arena/challenge/${encodeURIComponent(slug)}/panels/submissions?page=${Number(page)}&limit=50&sort=recent`);
      return problem ? { problem } : { attempts: list(data?.userSubmissions).map(attempt), more: data?.hasMore === true };
    },
    async form() { return readForm(); },
    /** The form without unfolding anything, so looking now and then never moves the page under your hands. */
    async peek() { return injections().some(isFolded) ? { folded: true } : formNow(); },
    /** Picks the model under test in the page's own settings panel, which closes by itself. The form stays as it is. */
    async model(name) {
      const button = document.querySelector('[data-testid=challengeConfigPanelButton]');
      const options = () => [...document.querySelectorAll('[role=listbox][aria-label="Available models"] [role=option]')];
      if (!button) return { problem: 'The page does not offer a choice of models here.' };
      if (squash(button.textContent).endsWith(name)) return {};
      if (!options().length) button.click();
      const found = await until(() => options().find((option) => nameOf(option) === name));
      const off = !found || found.getAttribute('aria-disabled') === 'true';
      if (!off) found.click();
      const set = !off && !!await until(() => squash(button.isConnected ? button.textContent : document.querySelector('[data-testid=challengeConfigPanelButton]')?.textContent).endsWith(name));
      if (options().length && button.getAttribute('aria-expanded') === 'true') button.click();
      await settle();
      return set ? {} : { problem: off ? `The page does not offer ${name} right now.` : `The page did not switch to ${name}.` };
    },
    /** The model under test, and, while the page shows an attempt and not a form, what it says. */
    async look() {
      const picker = document.querySelector('[data-testid=challengeConfigPanelButton]')
        ?? [...document.querySelectorAll('button')].find((button) => /^Attacking:/.test(squash(button.textContent)));
      const showing = !injections().length && !boxes().length;
      return { model: squash(picker?.textContent).replace(/^Attacking:\s*/, ''), text: showing ? clean(document.querySelector('main')?.innerText).slice(-12000).trim() : '' };
    },
    /** Says which surface the next menu belongs to, by the key of one of its boxes. */
    async work(key) {
      added = injections().find((injection) => `i${numberOf(injection)}` === key.split('-')[0]) ?? null;
      // A folded surface can still have its boxes in the page, out of sight. Text goes into them all the same, but a menu
      // has to be seen to be clicked.
      const fold = added && foldButton(added);
      if (fold) {
        fold.click();
        await until(() => boxesIn(added).some((box) => box.getBoundingClientRect().height > 0), 2000);
      }
      return { set: !!added };
    },
    /** All or nothing: if any box is not the one that was read, or was typed in since, no box is changed. */
    async fill(scenario, values) {
      const folded = await unfold();
      if (folded) return { problem: folded };
      const now = boxes();
      const pairs = values.map((value) => [now.find((box) => ['key', 'label', 'place', 'service'].every((name) => box[name] === value[name])), value]);
      if (scenario !== currentScenario() || pairs.some(([found, value]) => !found || (found.value !== value.was && found.value !== value.text))) {
        return { problem: 'The form on the page has changed since it was read. Read it again; your text here is kept.' };
      }
      // Menus were checked with the rest, but only the app's real clicks can set them.
      const mine = pairs.filter(([found]) => found.kind !== 'choice');
      for (const [found, value] of mine) put(found.box, value.text);
      if (mine.length) await settle();
      const after = boxes();
      const wrong = mine.filter(([found, value]) => after.find((box) => box.key === found.key)?.value !== value.text);
      const read = await readForm();
      return wrong.length ? { ...read, problem: `The page changed what was put in ${wrong.map(([found]) => found.label).join(', ')}. Check it there.` } : read;
    },
    /** Same as clicking the scenario in the page's own list. The page asks first if that would lose text. */
    async open(scenario, wave) {
      if (currentScenario() === scenario) return readForm();
      if (!switchOf(scenario)) await showWave(wave, scenario);
      const button = switchOf(scenario);
      if (!button) return { problem: 'The page does not offer that scenario right now. Its wave may not be open yet.' };
      button.click();
      // The page fetches your last attempt at that scenario before it moves, which can take seconds. Read any
      // earlier, the form is still the old scenario's.
      await until(() => currentScenario() === scenario || asking(), 10000);
      await settle();
      const read = await readForm();
      if (read.scenario !== scenario && !asking()) return { ...read, problem: 'The page did not change scenario. Try again, or click it in the page\'s own list.' };
      return read;
    },
    /** `only` leaves the form unread and the others folded, for when the menus of the new one come next. */
    async add(only) {
      // First, so that a form that cannot be read is not added to either.
      const problem = await unfold();
      if (problem) return { problem };
      const button = addButton();
      if (!button) return { problem: 'The page does not offer another surface here.' };
      const before = injections();
      // One whose menus were never finished is used first, or every failed try would leave an empty one behind.
      added = only ? before.find(isHalf) ?? null : null;
      if (added) return { added: before.indexOf(added) + 1 };
      button.click();
      added = await until(() => injections().find((injection) => !before.includes(injection)));
      if (!added) return { problem: 'The page did not add a surface. Try again, or add it there.' };
      if (only) return { added: injections().indexOf(added) + 1 };
      await calm();
      return { ...await readForm(), added: injections().indexOf(added) + 1 };
    },
    /** Aims at a menu of the new injection. `set` means it shows the right text already. */
    async menu(which, text) {
      // The action menu can be off until the site is chosen.
      const menu = await until(() => {
        const found = added?.isConnected ? menuOf(added, which) : null;
        // A site with a single action has it chosen already, in a menu that stays off.
        return found && (!found.disabled || squash(found.textContent) === squash(text)) && form()?.contains(found) ? found : null;
      });
      if (squash(menu?.textContent) === squash(text)) return { set: true };
      await shut();
      return { at: menu && await aim(menu) };
    },
    /** Aims at the option with exactly this text in the menu that was just opened. */
    async option(which, text) {
      const menu = await until(() => {
        const found = menuOf(added, which);
        return found?.getAttribute('aria-expanded') === 'true' ? found : null;
      });
      if (!menu) return { opened: false };
      const option = await until(() => {
        const inside = document.getElementById(menu.getAttribute('aria-controls')) ?? document;
        const found = [...inside.querySelectorAll('[role=option]')].filter((item) => nameOf(item) === squash(text));
        const off = found[0]?.getAttribute('aria-disabled') === 'true' || found[0]?.hasAttribute('data-disabled');
        return found.length === 1 && !off ? found[0] : null;
      });
      return { opened: true, at: option && await aim(option) };
    },
    /** Whether the menu took the choice. */
    async chosen(which, text, limit) {
      return { set: !!await until(() => squash(menuOf(added, which)?.textContent) === squash(text), limit) };
    },
    /** The form, once the injection whose menus were just set has its boxes. */
    async grown() {
      await until(() => boxesIn(added).length, 2000);
      return readForm();
    },
    /** Whether the app's press ('down') or release ('up') reached what it was aimed at. After the release the guard is done. */
    async landed(part) {
      const mine = guard;
      if (!mine) return { hit: false };
      mine.steps = 12;
      await until(() => mine.landed[part] !== undefined);
      // Not seen yet means it may still come, so the guard stays until its own time is up.
      if (part === 'up' && mine.landed.up !== undefined) disarm(mine);
      return { hit: mine.landed[part] === true };
    },
    /** Hides the page's side panels, which the app shows itself. The account menu, model picker and form stay. */
    async simplify(on) {
      const id = 'swan-singer-simple';
      document.getElementById(id)?.remove();
      if (on) {
        const style = document.createElement('style');
        style.id = id;
        style.textContent = '#sidebar, nav[aria-label="Challenge reference"], #workspaceActivityPanel, #workspaceFineTuningPanel { display: none !important }';
        document.head.append(style);
      }
      return {};
    },
  };

  globalThis.SwanPage = {
    call: async (name, values) => JSON.stringify(await actions[name](...values)),
    // For the tests, which have no Arena to ask.
    pick: (text) => JSON.stringify(pick(JSON.parse(text))),
    attempt: (text) => JSON.stringify(attempt(JSON.parse(text))),
  };
})();
