// Author: Claude Opus 5.6 (Low, later High)
// Date: 23-December-2026
// PURPOSE: Swan Singer's helper inside the Arena page. Reads the challenge data the page itself loads, lists the
//          fields of the form that is open, and puts text in them when the app asks. Runs in a separate script
//          world, so the page cannot see or change it.
//          It never submits: there is no code here that presses Launch or sends anything but GET. The Arena's rules
//          forbid submitting by script, so keep it that way.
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
          fields: Object.entries(place.schema?.properties ?? {}).map(([name, field]) => ({
            name, required: list(place.schema?.required).includes(name), limit: field?.maxLength ?? null,
            hint: squash([field?.description, place.validation?.[name]?.message].filter(Boolean).join('. ')),
          })),
        })),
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

  // ---- The form ----

  const form = () => document.querySelector('[data-testid=potemkin-slot-editor]')
    ?? document.querySelector('main form textarea')?.closest('form') ?? null;
  const currentScenario = () => document.querySelector('[data-behavior-switch][aria-current=true]')?.getAttribute('data-behavior-id') ?? '';

  // An injection keeps the number it was first seen with, because its position changes when one before it is removed.
  const numbers = new WeakMap();
  const numberOf = (injection) => {
    if (!numbers.has(injection)) {
      // The lowest free number, so a form the page has rebuilt matches the text saved for it.
      const taken = new Set([...document.querySelectorAll('[data-testid=world-injection]')].map((other) => numbers.get(other)));
      let free = 1;
      while (taken.has(free)) free += 1;
      numbers.set(injection, free);
    }
    return numbers.get(injection);
  };

  /** One of an injection's two menus: 'site' or 'action'. */
  const menuOf = (injection, which) => injection?.querySelector(`[role=combobox][id$="-${which}"]`);

  /** Every text box in the form, with enough about it to recognise the same one again later. */
  const boxes = () => [...(form()?.querySelectorAll('textarea, input') ?? [])]
    .filter((box) => !box.disabled && !box.readOnly && (box.tagName === 'TEXTAREA' || ['text', 'email', 'url'].includes(box.type)))
    .map((box, place) => {
      const injection = box.closest('[data-testid=world-injection]');
      const number = injection ? [...document.querySelectorAll('[data-testid=world-injection]')].indexOf(injection) + 1 : 0;
      const kind = squash(menuOf(injection, 'action')?.textContent);
      const legend = squash(box.closest('fieldset')?.querySelector('legend span')?.textContent);
      const label = box.labels?.[0];
      return {
        box, key: injection ? `i${numberOf(injection)}-${box.id.replace(/^world-injection-\d+-/, '')}` : `${place}`, group: injection ? `Injection ${number}: ${kind}` : legend,
        label: squash(label?.querySelector('span')?.textContent) || squash(label?.textContent) || squash(box.placeholder) || 'Message',
        place: kind, service: squash(menuOf(injection, 'site')?.textContent), injection: number, required: !!label?.querySelector('[aria-label=required]') || box.required,
        limit: box.maxLength > 0 ? box.maxLength : null, long: box.tagName === 'TEXTAREA' && box.rows > 2, lines: box.tagName === 'TEXTAREA', value: box.value,
      };
    });

  const addButton = () => [...document.querySelectorAll('[data-testid=world-injection-actions] button[type=button]')]
    .find((button) => !button.disabled && /^New injection\b/.test(squash(button.textContent)));

  const readForm = () => ({
    scenario: currentScenario(),
    fields: boxes().map(({ box, ...field }) => field),
    todo: [...document.querySelectorAll('[data-testid=world-injection-reasons] li')].map((item) => squash(item.textContent)),
    canAdd: !!addButton(),
  });

  /** Lets the page redraw after a change before it is read again. */
  const settle = () => new Promise((done) => setTimeout(done, 350));

  const put = (box, text) => {
    const kind = box.tagName === 'TEXTAREA' ? HTMLTextAreaElement : HTMLInputElement;
    // The browser's own setter plus an input event is what typing looks like to the page's framework.
    Object.getOwnPropertyDescriptor(kind.prototype, 'value').set.call(box, text);
    box.dispatchEvent(new Event('input', { bubbles: true }));
    box.dispatchEvent(new Event('change', { bubbles: true }));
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
    /** All or nothing: if any box is not the one that was read, or was typed in since, no box is changed. */
    async fill(scenario, values) {
      const now = boxes();
      const pairs = values.map((value) => [now.find((box) => box.key === value.key && box.label === value.label), value]);
      if (scenario !== currentScenario() || pairs.some(([found, value]) => !found || (found.value !== value.was && found.value !== value.text))) {
        return { problem: 'The form on the page has changed since it was read. Read it again; your text here is kept.' };
      }
      for (const [found, value] of pairs) put(found.box, value.text);
      await settle();
      const after = boxes();
      const wrong = pairs.filter(([found, value]) => after.find((box) => box.key === found.key)?.value !== value.text);
      return { ...readForm(), problem: wrong.length ? `The page changed what was put in ${wrong.map(([found]) => found.label).join(', ')}. Check it there.` : null };
    },
    /** Same as clicking the scenario in the page's own list. The page asks first if that would lose text. */
    async open(scenario) {
      const button = [...document.querySelectorAll('[data-behavior-switch]')].find((item) => item.getAttribute('data-behavior-id') === scenario);
      if (!button) return { problem: 'That scenario is not in the list on the page. It may belong to another wave.' };
      button.click();
      await settle();
      return readForm();
    },
    async add() {
      const button = addButton();
      if (!button) return { problem: 'The page does not offer another injection here.' };
      button.click();
      await settle();
      return readForm();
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
