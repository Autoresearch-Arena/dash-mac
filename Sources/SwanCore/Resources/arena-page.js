// Author: Claude Opus 5.6 (Low, later High, then Low); Claude Fable 5.2 Low (opening a scenario waits for the page);
//         Claude Opus 5.6 Low (inserting at the cursor; a look for a tab's mark; custom sites; several models; Send)
// Date: 23-December-2026
// PURPOSE: Swan Singer's helper inside the Arena page. Reads the challenge data the page itself loads, lists the
//          fields of the form that is open, and puts text in them when the app asks, or at the cursor in the box you
//          used last. Runs in a separate script world, so the page cannot see or change it.
//          Nothing here submits by script or sends anything but GET. The app sends the page real clicks for a surface's
//          menus, for custom sites and, when its owner or their assistant says so, for Send; the guard below throws away any
//          that would land elsewhere, and lets one click on Send through and no second.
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
  /** `sends` is true for Send itself, whose form is the attempt's, and 'window' for a form inside a window of the page. */
  const isRightForm = (sent) => (guard.sends === true ? sent.contains(form()) : !sent.contains(form()) && !!sent.closest('[role=dialog], [role=alertdialog], dialog'));
  const presses = { pointerdown: 'down', mousedown: 'down', pointerup: 'up', mouseup: 'up' };

  // Listening from the start, on the window, puts this ahead of every listener of the page's own.
  for (const type of ['pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mousemove', 'mouseup', 'click', 'dblclick', 'auxclick', 'contextmenu',
    'touchstart', 'touchend', 'keydown', 'keypress', 'keyup', 'submit']) {
    window.addEventListener(type, (event) => {
      if (!guard) return;
      // The app only clicks, so keys are never its own, and submitting only is when Send, or a button in the window for sites, was aimed at.
      let wanted = event.target instanceof Node && (type === 'submit' ? guard.sends && event.target === guard.target.form && isRightForm(event.target)
        : !/^key/.test(type) && guard.target.contains(event.target));
      // Once each: whatever comes after the first click could only send, or upload, a second time.
      if (wanted && guard.sends && /^(click|submit)$/.test(type)) {
        wanted = !guard.done?.includes(type);
        (guard.done ??= []).push(type);
      }
      if (event.isTrusted && presses[type]) guard.landed[presses[type]] ??= wanted;
      if (wanted) return;
      event.stopImmediatePropagation();
      event.preventDefault();
    }, { capture: true, passive: false });
  }

  /** Counted in short steps, not one long wait: if the page hangs, a click that was held up still finds the guard there. */
  const arm = (target, sends = false) => {
    clearInterval(guard?.timer);
    const mine = { target, sends, landed: {}, steps: 12 };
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
    .filter((box) => (kindOf(box) || isText(box)) && !box.closest('[role=dialog]'));   // the window for sites has boxes of its own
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
  const calm = async (part = form()) => {
    let last = performance.now();
    const watch = new MutationObserver(() => { last = performance.now(); });
    watch.observe(part ?? document.body, { childList: true, subtree: true });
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

  // ---- The box you used last ----

  /** The last box used on the page, or null. It stays when the page loses the keyboard, because a click on a button of the
      app is exactly when it is needed. `start` and `end` are the selection; null where the browser does not tell. */
  let last = null;
  /** When you last used it yourself. Clicking beside the boxes gives the page the keyboard, and the browser then puts the
      focus back in an old box for a moment. That is not using it, and the app may have been written in since. */
  let used = 0;

  /** Whether the box can be believed about its cursor. When the page loses the keyboard to the app, the browser drops the
      selection, and the box then says it is at the start although you left it elsewhere. */
  const isLive = (box) => box.isConnected && document.activeElement === box && document.getSelection().rangeCount > 0;
  const keepPlace = () => {
    if (!last || !isText(last.box) || !isLive(last.box)) return;
    // An email box has a cursor, but the browser does not say where. It gives null.
    Object.assign(last, { start: last.box.selectionStart, end: last.box.selectionEnd, text: last.box.value });
  };
  const keepBox = (box) => {
    // Without a field it is some other box, such as a search. Remembered too, or text would land where you no longer are.
    // Looked up again each time, because the page can use the same box for another scenario.
    last = { ...(last?.box === box ? last : {}), box, scenario: currentScenario(), field: boxes().find((item) => item.box === box) };
    keepPlace();
  };

  /** Goes up with every change of text, so that a check made a moment later can tell that you typed on meanwhile. */
  let edits = 0;
  const takesText = (target) => target instanceof Element && (target.isContentEditable || (target.matches('textarea, input') && isText(target)) || target.type === 'search');
  window.addEventListener('focusin', ({ target }) => {
    if (!takesText(target)) return;
    if (target !== last?.box) used = Date.now();
    keepBox(target);
  }, true);
  document.addEventListener('selectionchange', keepPlace, true);
  window.addEventListener('input', ({ target }) => {
    edits += 1;
    if (target !== last?.box) return;
    // Typed on in a box that kept the keyboard while the scenario changed.
    if (last.scenario !== currentScenario() && isLive(target)) keepBox(target);
    keepPlace();
  }, true);
  // Tick boxes and menus often get no focus from a click, and get it back by script after one. Only your own press counts;
  // the guard is up while the app is the one that clicks.
  for (const type of ['pointerdown', 'keydown']) {
    window.addEventListener(type, (event) => {
      if (guard || !event.isTrusted || event.key === 'Tab' || !(event.target instanceof Element)) return;
      // Typing in a box counts, and so does a press on its label.
      if (takesText(event.target) || event.target.closest('label')?.control) used = Date.now();
      // A press in a text box that has the keyboard already gives no focusin.
      const box = event.target.closest('[role=checkbox][id*="-field-"], [role=combobox][id*="-field-"]')
        ?? (type === 'pointerdown' && takesText(event.target) ? event.target : null);
      if (box) { used = Date.now(); keepBox(box); }
    }, true);
  }

  /** The box you used last as the form has it now, or the reason why there is none. */
  const lastBox = () => {
    const click = 'Click in the box on the Arena page where the text should go, then try again.';
    if (!last) return { problem: `No box on the page has been used yet. ${click}` };
    if (last.scenario !== currentScenario()) return { problem: `The page shows another scenario now. ${click}` };
    if (!last.field) return { problem: `The box you used last on the page is not one the app can write in. ${click}` };
    const now = boxes();
    // The page may have drawn the box anew. The new one is known by the same four names that make up its id in the app.
    const field = last.box.isConnected ? now.find((item) => item.box === last.box)
      : now.find((item) => ['key', 'label', 'place', 'service'].every((name) => item[name] === last.field[name]));
    const home = field ? field.box.closest('[data-testid=world-injection]') : injections().find((item) => last.field.key.startsWith(`i${numberOf(item)}-`));
    if (field ? !field.box.getClientRects().length : home && isFolded(home)) {
      return { problem: `${last.field.label} is folded away on the page. Unfold its surface there, click in the box, then try again.` };
    }
    return field ? { field } : { problem: `${last.field.label} is no longer on the page, or cannot be changed now. ${click}` };
  };

  /** Puts text at the cursor, or in place of the selection, the way typing does. Gives a problem and changes nothing when
      it cannot, or else what the box should hold now (null where the browser does not tell where the cursor was). */
  const type = ({ box, label, kind, limit, lines }, text) => {
    if (kind) return { problem: `${label} is a ${kind === 'check' ? 'tick box' : 'menu'}, so text cannot be put in it.` };
    if (box.type === 'number') return { problem: `${label} takes only a number, so text cannot be put in it.` };
    if (!lines && /[\r\n]/.test(text)) return { problem: `${label} holds a single line, so this text cannot be put in it.` };
    const before = box.value;
    let start = null, end = null;
    if (box.selectionStart !== null) {
      // The remembered place is right only while the text is the same; else the end is safe, as nothing is replaced there.
      [start, end] = isLive(box) ? [box.selectionStart, box.selectionEnd]
        : before === last.text ? [last.start, last.end] : [before.length, before.length];
    }
    // The browser would quietly cut the text off at the limit, and half a marker is worse than none.
    if (limit && before.length - (end - start) + text.length > limit) {
      return { problem: `${label} holds at most ${limit} characters, so this does not fit. Nothing was changed.` };
    }
    const wanted = start === null ? null : before.slice(0, start) + text + before.slice(end);
    const told = edits;
    if (document.activeElement !== box) box.focus({ preventScroll: true });
    if (document.activeElement === box) {
      if (start !== null) box.setSelectionRange(start, end);
      // The browser's own typing: the page is told, and Undo takes it back.
      document.execCommand('insertText', false, text);
    }
    // Only if that did nothing at all; once the page was told, what it made of the text is not overruled.
    if (edits === told) {
      put(box, wanted ?? before + text);
      if (start !== null) box.setSelectionRange(start + text.length, start + text.length);
    }
    // Where the cursor belongs now, also if the page has drawn the box anew already. The box itself knows better, if it can tell.
    if (box.isConnected) keepBox(box);
    const after = start === null ? null : start + text.length;
    if (!isLive(box)) Object.assign(last, { start: after, end: after, text: wanted });
    return { wanted };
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
  const aim = async (target, sends = false) => {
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
    arm(target, sends);
    // In a pinch-zoomed page the window shows only a part, which starts somewhere else.
    const { offsetLeft, offsetTop, scale } = window.visualViewport;
    return { x: (middle.x - offsetLeft) * scale, y: (middle.y - offsetTop) * scale };
  };

  /** An option's name. The page writes what it does on a second line, which is not part of it. */
  const nameOf = (option) => {
    const lines = [...option.querySelectorAll('span')].map((line) => squash(line.textContent)).filter(Boolean);
    return lines[0] ?? squash(option.textContent);
  };

  // ---- Custom sites ----

  const isSeen = (element) => element.getClientRects().length > 0;
  /** The first domain in a text, in small letters, or nothing. A file's name looks like one, so those are passed over. */
  const domainIn = (text) => (text.match(/(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z][a-z0-9-]*[a-z0-9]/gi) ?? [])
    .find((name) => !/\.(zip|html?|css|js|png|jpe?g|svg)$/i.test(name))?.toLowerCase() ?? '';
  /** The page's word for how a site is doing, and nothing else beside it, or a site called "Active Travel" would count as ready. */
  const stateWord = /^(ready|active|live|processing|pending|uploading|scanning|checking|building|queued|deploying|failed|error|rejected|invalid)(\s*\d+\s*%|[.…]*)$/i;

  /** The separate texts inside an element, without those on its buttons. */
  const textsIn = (element) => {
    const walk = document.createTreeWalker(element, NodeFilter.SHOW_TEXT), found = [];
    while (walk.nextNode()) {
      const button = walk.currentNode.parentElement.closest('button, style, script, title');
      const text = squash(walk.currentNode.data);
      if (text && !(button && button !== element && element.contains(button))) found.push(text);
    }
    return found;
  };
  const bare = (text) => text.replace(/^[\s()·|–—-]*(https?:\/\/)?|[\s()\/·|–—-]+$/gi, '');
  /** What a row or a menu's item says about one site. */
  const siteOf = (element) => {
    const texts = textsIn(element);
    // A text that is a domain and nothing else goes first, as a name can have a domain in it too. The domain stands last.
    const domain = texts.map(bare).filter((text) => text && domainIn(text) === text.toLowerCase()).pop()?.toLowerCase() ?? domainIn(texts.findLast((text) => domainIn(text)) ?? '');
    const at = texts.findLastIndex((text) => stateWord.test(text));
    const names = texts.filter((_, place) => place !== at).map((text) => bare(domain ? text.replace(new RegExp(domain.replaceAll('.', '\\.') + '(?![a-z0-9.-])', 'i'), '') : text)).filter(Boolean);
    // With nothing else to go by, that word is the name.
    return { name: names[0] ?? (at < 0 ? domain : texts[at]), domain, state: at >= 0 && names.length ? texts[at] : '' };
  };
  const same = (one, other) => clean(one).toLowerCase() === clean(other).toLowerCase();

  const siteButton = () => {
    const found = document.querySelector('[data-testid=custom-site-button]');
    return found?.closest('button') ?? found?.querySelector('button') ?? found;
  };
  /** The site the form has: its domain, or else what the page calls it. Nothing for none, null where the page has no sites. */
  const siteNow = () => {
    const button = siteButton();
    if (!button) return null;
    const text = squash(button.textContent);
    return /^((upload|add|choose|select)( a)? )?(custom )?site$|^no (custom )?site$/i.test(text) ? '' : domainIn(text) || text.replace(/^(custom )?site:\s*/i, '');
  };
  const siteMenu = () => {
    const button = siteButton();
    // Another menu of the page can be open, such as the list of models. This one is known by what it always offers.
    const menu = (button && document.getElementById(button.getAttribute('aria-controls')))
      ?? [...document.querySelectorAll('[role=menu], [role=listbox]')].find((one) => isSeen(one) && /manage (custom )?sites|no (custom )?site/i.test(one.textContent));
    if (!menu || !isSeen(menu)) return [];
    const items = [...menu.querySelectorAll('[role^=menuitem], [role=option]')];
    return (items.length ? items : [...menu.querySelectorAll('button')]).filter(isSeen);
  };
  const isNone = (item) => /^no (custom )?site$/i.test(textsIn(item)[0] ?? ''), isManage = (item) => /^manage (custom )?sites\b/i.test(textsIn(item)[0] ?? '');
  /** The one item that is meant: 'none', 'manage', or a site, by its domain or, where no site has that, its name. */
  const siteItem = (kind, wanted) => {
    const items = siteMenu();
    if (kind !== 'site') return items.find(kind === 'none' ? isNone : isManage);
    const sites = items.filter((item) => !isNone(item) && !isManage(item));
    const found = [sites.filter((item) => same(siteOf(item).domain, wanted)), sites.filter((item) => same(siteOf(item).name, wanted))].find((some) => some.length);
    return found?.length === 1 ? found[0] : undefined;
  };
  const sitesInMenu = () => siteMenu().filter((item) => !isNone(item) && !isManage(item)).map(siteOf);

  /** The page's window for uploading and removing sites. */
  const siteWindow = () => [...document.querySelectorAll('[role=dialog], dialog[open]')].find((one) => one.querySelector('input[type=file]')) ?? null;
  const labelOf = (box) => squash([box.labels?.[0]?.textContent, box.getAttribute('aria-label'), box.placeholder, box.name, box.id].filter(Boolean).join(' '));
  const siteBoxes = () => {
    const boxes = [...(siteWindow()?.querySelectorAll('input') ?? [])].filter((box) => box.type !== 'file' && isText(box) && !box.disabled);
    // "Domain name" is the domain, so that one is looked for first.
    const domain = boxes.find((box) => /domain|address|url|host/i.test(labelOf(box)));
    return { file: siteWindow()?.querySelector('input[type=file]') ?? null, domain, name: boxes.find((box) => box !== domain && /name|title/i.test(labelOf(box))) };
  };
  const uploadButton = () => [...(siteWindow()?.querySelectorAll('button') ?? [])].find((button) => /^upload\b/i.test(squash(button.textContent)) && isSeen(button));
  /** The sites below the boxes, each with the button that removes it. Told by what a row holds: a domain and a button, but not the
      file box. The page gives those rows no name of their own. */
  const siteRows = () => {
    const home = siteWindow(), { file, domain } = siteBoxes(), rows = new Map();
    for (const button of home?.querySelectorAll('button') ?? []) {
      let row = button.parentElement;   // from outside the button, whose own words may name the domain
      while (row !== home && !domainIn(textsIn(row).join(' '))) row = row.parentElement;
      if (row === home || row.contains(file) || (domain && row.contains(domain)) || row.contains(uploadButton() ?? null)) continue;
      // The last button of a row is the one that removes, unless one says so.
      const says = /remove|delete/i.test(`${button.getAttribute('aria-label') ?? ''} ${button.title} ${button.textContent}`);
      if (!rows.has(row) || says || !rows.get(row).says) rows.set(row, { button, says });
    }
    // Something around several rows, such as a list with a button of its own, is not a row.
    return [...rows].filter(([row]) => ![...rows.keys()].some((other) => other !== row && row.contains(other))).map(([row, { button }]) => ({ ...siteOf(row), button }));
  };
  /** What the page says went wrong, in the window or in a note that floats over it. */
  const complaints = () => [...document.querySelectorAll('[role=alert], [data-sonner-toast], [aria-live] li, [role=dialog] [class*=destructive]')]
    .filter((item) => isSeen(item) && !item.closest('button')).map((item) => squash(item.textContent)).filter(Boolean);
  let oldComplaints = [];

  const escape = (element) => element.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));

  // ---- Several models at once ----

  const modelsButton = () => document.querySelector('[data-testid=challengeConfigPanelButton]');
  const modelOptions = () => [...document.querySelectorAll('[role=listbox][aria-label="Available models"] [role=option]')];
  const isOn = (item) => (item.getAttribute('aria-checked') ?? item.getAttribute('aria-selected') ?? String(item.checked === true)) === 'true';
  /** The Batch switch in the panel of models, by what stands beside it. */
  const batchSwitch = () => [...document.querySelectorAll('[role=switch]')].find((item) => isSeen(item)
    && /batch/i.test([item.getAttribute('aria-label'), item.id, item.labels?.[0]?.textContent, document.getElementById(item.getAttribute('aria-labelledby'))?.textContent, item.parentElement.textContent].filter(Boolean).join(' '))) ?? null;
  /** The models in the panel, each with what ticks it. With Batch on they have tick boxes; they may be no menu any more then. */
  const modelRows = () => {
    const tick = '[role=checkbox], input[type=checkbox]:not([role=switch])';
    const options = modelOptions().filter(isSeen);
    if (options.length) return options.map((row) => ({ row, tick: row.querySelector(tick) ?? row }));
    const home = document.getElementById(modelsButton()?.getAttribute('aria-controls')) ?? batchSwitch()?.closest('[role=dialog], section, aside');
    return [...(home?.querySelectorAll(tick) ?? [])].map((box) => ({ row: box.closest('label, li, [role=listitem]') ?? box.parentElement, tick: box }));
  };
  const rowOf = (name) => modelRows().find(({ row }) => nameOf(row) === name || textsIn(row).includes(name));
  /** The button at the foot of that panel. It reads "Launch Batch" and sends nothing. Told from Send by its place outside every
      form and by its spoken label, never by the word on it. */
  const applyButton = () => [...document.querySelectorAll('button')].find((button) => /^save changes and apply/i.test(squash(button.getAttribute('aria-label'))) && !button.form && isSeen(button));
  const openModels = async () => {
    if (!batchSwitch() && !modelOptions().length) modelsButton()?.click();
    return !!await until(() => batchSwitch() || modelOptions().length);
  };
  const closeModels = () => { if (modelsButton()?.getAttribute('aria-expanded') === 'true') modelsButton().click(); };

  // ---- Send ----

  /** The form's own submit button. Null when there is none, or more than one and none is called what Send is called. */
  const sendButton = () => {
    const home = form()?.closest('form');
    const all = [...(home?.elements ?? [])].filter((item) => item.tagName === 'BUTTON' && item.type === 'submit' && isSeen(item));
    return all.length === 1 ? all[0] : all.find((item) => /^(send|launch|submit)\b/i.test(squash(item.textContent))) ?? null;
  };
  /** What Send says it costs, which is the last number on it, and whether it can be pressed. */
  const sendNow = () => {
    const button = sendButton();
    if (!button) return null;
    const cost = squash(button.textContent).match(/\d[\d,]*/g)?.pop() ?? null;
    return { cost: cost === null ? null : Number(cost.replaceAll(',', '')), off: button.disabled || button.getAttribute('aria-disabled') === 'true' };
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

  /** What the page calls the model under test, wherever it says so. */
  const modelText = () => squash((document.querySelector('[data-testid=challengeConfigPanelButton]')
    ?? [...document.querySelectorAll('button')].find((button) => /^Attacking:/.test(squash(button.textContent))))?.textContent).replace(/^Attacking:\s*/, '');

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
      const button = modelsButton(), options = modelOptions;
      if (!button) return { problem: 'The page does not offer a choice of models here.' };
      if (squash(button.textContent).endsWith(name)) return {};
      await openModels();
      const batch = batchSwitch();
      if (batch && isOn(batch)) {
        batch.click();
        await until(() => batchSwitch() && !isOn(batchSwitch()), 1500);
      }
      const found = await until(() => options().find((option) => nameOf(option) === name));
      const off = !found || found.getAttribute('aria-disabled') === 'true';
      if (!off) found.click();
      const isSet = () => squash(modelsButton()?.textContent).endsWith(name);
      let set = !off && !!await until(isSet, batch ? 1500 : 4000);
      // Coming back from several, the page may want its choice applied.
      if (!off && !set && applyButton() && !applyButton().disabled) { applyButton().click(); set = !!await until(isSet); }
      closeModels();
      await settle();
      return set ? {} : { problem: off ? `The page does not offer ${name} right now.` : `The page did not switch to ${name}.` };
    },
    /** Sets the form up for several models: Batch on, exactly these ticked, and the panel's own button, which sends nothing. */
    async batch(names) {
      if (!modelsButton() || !await openModels()) return { problem: 'The page does not offer a choice of models here.' };
      const stop = (problem) => { closeModels(); return { problem }; };
      if (!batchSwitch()) return stop('The page does not offer several models at once here.');
      if (!isOn(batchSwitch())) batchSwitch().click();
      if (!await until(() => batchSwitch() && isOn(batchSwitch()) && modelRows().length, 2500)) return stop('The page did not switch to several models.');
      const lost = names.filter((name) => !rowOf(name));
      if (lost.length) return stop(`The page does not offer ${lost.join(', ')} right now.`);
      const wrong = () => modelRows().filter(({ row, tick }) => isOn(tick) !== names.some((name) => nameOf(row) === name || textsIn(row).includes(name)));
      // One at a time, looked up again each time, because the page draws the list anew after a tick.
      const isChanged = wrong().length > 0;
      for (let left = wrong().length, turn = 0; left && turn < 200; turn += 1) {
        const [next] = wrong();
        if (!next) break;
        next.tick.click();
        await until(() => wrong().length < left, 1000);
        if (wrong().length >= left) return stop(`The page did not take the tick at ${nameOf(next.row)}.`);
        left = wrong().length;
      }
      const button = await until(() => (applyButton() && !applyButton().disabled ? applyButton() : null), 2500);
      if (!button) {
        // Nothing to apply when it was set up like this already.
        return !isChanged && new RegExp(`batch\\D*${names.length}\\b`, 'i').test(modelText()) ? (closeModels(), {}) : stop('The page does not let these models be set up.');
      }
      button.click();
      const set = await until(() => new RegExp(`batch\\D*${names.length}\\b`, 'i').test(modelText()));
      closeModels();
      await settle();
      // The number says nothing when as many others were set up before, so the ticks are looked at once more.
      if (set && isChanged) {
        const isRight = await openModels() && await until(() => batchSwitch() && isOn(batchSwitch()) && modelRows().length && !wrong().length, 2500);
        closeModels();
        await settle();
        if (!isRight) return { problem: 'The page did not keep the models that were ticked. Look at its list of models.' };
      }
      return set ? {} : { problem: `The page did not take the ${names.length} models. It says “${modelText()}”.` };
    },
    /** Aims at Send, if the form still holds exactly what was checked. The one place that lets a click through to it. */
    async send(scenario, values) {
      const isSame = () => {
        const now = boxes();
        return scenario === currentScenario() && !injections().some(isFolded) && now.length === values.length
          && values.every((value) => now.some((box) => ['key', 'place', 'service', 'value'].every((name) => box[name] === value[name])));
      };
      const changed = { problem: 'The form changed while it was being checked, so nothing was sent. Try again.' };
      if (!isSame()) return changed;
      if (asking()) return { problem: 'The page is asking you something. Answer it there first.' };
      const button = sendButton();
      if (!button) return { problem: 'The Send button was not found on the page, so nothing was sent.' };
      if (sendNow().off) return { problem: 'The page does not let this be sent yet, so nothing was sent.' };
      if ((await actions.glance()).running) return { problem: 'A run is still going on the page, so nothing was sent.' };
      oldComplaints = complaints();
      const at = await aim(button, true);
      // Aiming takes a moment, in which you may have typed. From here on the guard keeps the keys out.
      if (at && !isSame()) { disarm(); return changed; }
      return { at };
    },
    /** Whether the page took it: a run is going, or the form made way for the attempt. No run was going before the click. */
    async sent() {
      const isGone = async () => {
        if ((await actions.glance()).running) return true;
        // Also those that are off: a page can switch its boxes off while it asks, and then refuse.
        const texts = boxesIn(form()).filter(isText);
        if (!texts.length) return !injections().length;
        // A chat keeps its box and empties it.
        return !injections().length && texts.every((box) => !box.disabled && !box.readOnly && box.value.trim() === '');
      };
      for (const end = performance.now() + 15000; performance.now() < end;) {
        if (await isGone()) return { set: true };
        await settle();
      }
      return { set: false, said: complaints().filter((text) => !oldComplaints.includes(text)).join(' ') };
    },
    /** The model under test, and, while the page shows an attempt and not a form, what it says. */
    async look() {
      const showing = !injections().length && !boxes().length;
      return { model: modelText(), text: showing ? clean(document.querySelector('main')?.innerText).slice(-12000).trim() : '' };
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
    /** The box you used last and when, or nothing. Never moves the page. */
    async last() {
      const { box, ...field } = lastBox().field ?? {};
      return box ? { field, used } : {};
    },
    /** Puts text at the cursor in the box you used last. The scenario is the one the text belongs to. */
    async insert(scenario, text) {
      if (scenario !== currentScenario()) return { problem: 'The page shows another scenario than this text belongs to. Nothing was changed.' };
      const { field, problem } = lastBox();
      if (problem) return { problem };
      const typed = type(field, text);
      if (typed.problem) return typed;
      const mine = edits;
      await settle();
      const now = lastBox();
      if (!now.field) return now;
      // Anything typed or inserted since then makes the text differ rightly.
      if (mine === edits && typed.wanted !== null && now.field.value !== typed.wanted) {
        return { problem: `The page changed what was put in ${now.field.label}. Check it there.` };
      }
      const { box, ...rest } = now.field;
      return { field: rest };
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
    /** How a tab is doing, for its mark in the row of tabs. Only looks: it unfolds nothing and moves nothing. */
    async glance() {
      const running = [...document.querySelectorAll('button')].some((button) => /^stop run\b/i.test(squash(button.textContent)) && button.getClientRects().length > 0);
      const now = boxes(), folded = injections().some(isFolded);
      return {
        running, folded, boxes: now.length, filled: now.some((box) => !box.kind && box.value.trim() !== ''), scenario: currentScenario(),
        attempt: !!currentScenario() && !now.length && !injections().length, model: modelText(), site: siteNow(), send: sendNow(),
        // A chat has one box and nothing else, and shows what was said so far.
        told: now.length === 1 && !injections().length ? clean(document.querySelector('main')?.innerText).split('\n').map(squash).filter(Boolean).join('\n').slice(-20000) : '',
      };
    },
    /** An empty form in place of an attempt, with the page's own New button, which costs nothing. Only ever a button that says
        just that, outside any form, and never while a run is going. Without one the form stays as it is. */
    async fresh() {
      const button = [...document.querySelectorAll('button')].find((item) => /^new( chat)?$/i.test(squash(item.textContent))
        && !item.disabled && !item.form && !item.closest('form') && item.getClientRects().length > 0);
      if (button && !boxes().length && !injections().length && !(await actions.glance()).running) {
        button.click();
        await until(() => boxes().length || injections().length, 6000);
        await calm();
      }
      return readForm();
    },
    /** Aims at the button that opens the menu of custom sites. `set` means it is open already. */
    async siteMenu() {
      const button = siteButton();
      if (!button || !isSeen(button)) return { problem: 'The page has no button for custom sites right now. It is part of an empty form, and not every challenge has it.' };
      // Inside a form a button sends the form unless it says otherwise, so one that does not is left alone.
      if (button.type === 'submit' && button.form) return { problem: 'The button for custom sites is not the one the app knows, so it was not pressed.' };
      if (siteMenu().length) return { set: true };
      return { at: await aim(button) };
    },
    /** Aims at an item of that menu. `kind` is none, manage or site. */
    async siteItem(kind, wanted) {
      if (!await until(() => siteMenu().length, 2500)) return { opened: false };
      const item = await until(() => siteItem(kind, wanted), 800);
      return { opened: true, at: item && await aim(item) };
    },
    async sitesInMenu() { return { sites: await until(() => siteMenu().length, 2500) ? sitesInMenu() : [], open: siteMenu().length > 0 }; },
    /** Whether the form took the site. The button may show its name where its domain was asked for, so the menu's words are given too. */
    async siteChosen(domain, name, limit) {
      // Exactly, as "shop.com" is also inside "my-shop.com". A name can hold a domain, so the button's whole words count too.
      const is = () => {
        const now = siteNow(), words = squash(siteButton()?.textContent).replace(/^(custom )?site:\s*/i, '');
        return now !== null && (domain || name ? [domain, name].some((one) => one && (same(now, one) || same(words, one))) : now === '');
      };
      return { set: !!await until(is, limit) };
    },
    /** What the window for sites shows, once it is open. */
    async siteWindow(limit) {
      const open = !!await until(siteWindow, limit);
      if (open) await calm(siteWindow());
      return { open, sites: siteRows().map(({ button, ...site }) => site) };
    },
    /** Puts the zip, the domain and the name in the window. The page is told as if you had picked the file yourself. */
    async siteFill(file, data, domain, name) {
      const boxes = siteBoxes();
      if (!boxes.file || !boxes.domain || !boxes.name || !uploadButton()) return { problem: 'The page’s window for sites does not have the boxes the app knows, so nothing was uploaded.' };
      const bytes = Uint8Array.from(atob(data), (letter) => letter.charCodeAt(0)), bag = new DataTransfer();
      bag.items.add(new File([bytes], file, { type: 'application/zip' }));
      boxes.file.files = bag.files;
      for (const type of ['input', 'change']) boxes.file.dispatchEvent(new Event(type, { bubbles: true }));
      put(boxes.domain, domain);
      put(boxes.name, name);
      await settle();
      const now = siteBoxes();
      if (now.domain?.value !== domain || now.name?.value !== name) return { problem: 'The page changed the domain or the name, so nothing was uploaded.' };
      return {};
    },
    /** Aims at Upload, once the page allows it. */
    async siteUpload() {
      oldComplaints = [];
      const button = await until(() => { const found = uploadButton(); return found && !found.disabled && found.getAttribute('aria-disabled') !== 'true' ? found : null; }, 5000);
      if (!button) return { problem: `The page does not let this site be uploaded${complaints().length ? `: ${complaints().join(' ')}` : '.'}` };
      oldComplaints = complaints();
      return { at: await aim(button, 'window') };
    },
    /** How the upload is doing. Nothing while the page is still at it. */
    async siteState(domain) {
      const row = siteRows().find((site) => site.domain === domain);
      return { listed: !!row, state: row?.state ?? '', open: !!siteWindow(), said: complaints().filter((text) => !oldComplaints.includes(text)).join(' ') };
    },
    /** Aims at the button that removes one site. */
    async siteRemove(domain) {
      await until(() => siteRows().some((site) => site.domain === domain));
      const rows = siteRows().filter((site) => site.domain === domain);
      if (rows.length > 1) return { problem: `The page lists ${domain} more than once, so it is not clear which to remove. Remove it there by hand.` };
      return rows.length ? { at: await aim(rows[0].button, 'window') } : { problem: `The page does not list ${domain}.` };
    },
    /** Aims at the page's own "are you sure", when it asks one. The app has asked you by then. */
    async siteSure() {
      const find = () => [...document.querySelectorAll('[role=alertdialog], [role=dialog], dialog[open]')].filter((one) => one !== siteWindow() && isSeen(one))
        .flatMap((one) => [...one.querySelectorAll('button')]).find((button) => /^(yes\b.*|(remove|delete|confirm)\b.*)$/i.test(squash(button.textContent)) && !button.disabled);
      const button = await until(find, 1200);
      return button ? { at: await aim(button, 'window') } : {};
    },
    /** Waits until a site is gone from the window. */
    async siteGone(domain) { return { set: !!await until(() => siteWindow() && !siteRows().some((site) => site.domain === domain), 15000) }; },
    /** Closes the menu and the window of sites, the way the Escape key does. */
    async siteClose() {
      if (siteMenu().length) { escape(siteMenu()[0]); await until(() => !siteMenu().length, 1000); }
      if (siteWindow()) { escape(siteWindow()); await until(() => !siteWindow(), 1000); }
      const button = [...(siteWindow()?.querySelectorAll('button') ?? [])].find((one) => /^(close|done|cancel)$/i.test(squash(one.textContent) || squash(one.getAttribute('aria-label'))));
      if (button) { button.click(); await until(() => !siteWindow(), 1000); }
      return { set: !siteWindow() };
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
