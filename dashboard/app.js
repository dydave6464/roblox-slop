// Everything shown here comes from /api/state. The only thing sent back is the chosen plot design. Text is always set with textContent.
const POLL_MS = 2000;
const FILE_LABELS = {
  rarities: 'rarity list', robots: 'robot list', model_status: 'model progress', tasks: 'task list',
  plots: 'plot design list', plot_status: 'plot design progress', plot_choice: 'plot choice',
  cores: 'power core list', core_status: 'power core progress',
  biomes: 'biome list', guards: 'guard list', biome_status: 'biome progress',
};
const ROBOT_STATUS = {
  pending: 'Pending', building: 'Building', done: 'Done', failed: 'Failed', unknown: 'Unknown',
};
const TASK_STATUS = {
  in_progress: 'In progress', blocked: 'Blocked', pending: 'Pending', done: 'Done', unknown: 'Unknown',
};
const EMPTY_COLUMN = {
  in_progress: 'Nothing is being worked on right now.', blocked: 'Nothing is stuck.',
  pending: 'Nothing is waiting to start.', done: 'Nothing is finished yet.',
};

const $ = (id) => document.getElementById(id);
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');

const files = {};              // last good copy of each data file
const versions = {             // which 3D files and pictures exist, per folder
  robots: { models: {}, renders: {} }, plots: { models: {}, renders: {} },
  cores: { models: {}, renders: {} }, biomes: { models: {}, renders: {} },
};
let robots = [];
let plots = [];
let cores = [];
let biomes = [];
let connected = null;          // null until the first answer
let lastUpdate = null;
let retryRound = 0;            // goes up after a reconnect so failed pictures are tried again
let statusFilter = '';
let rarityFilter = '';
let previousStatus = null;

// ---------- small helpers ----------

function el(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function setText(node, text) {
  if (node.textContent !== text) node.textContent = text;
}

function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('class', 'icon');
  svg.setAttribute('aria-hidden', 'true');
  svg.append(document.createElementNS('http://www.w3.org/2000/svg', 'use'));
  setIcon(svg, name);
  return svg;
}

function setIcon(svg, name) {
  const shape = name === 'in_progress' ? 'building' : name;
  svg.firstElementChild.setAttribute('href', `#i-${shape}`);
}

function setSwatch(node, colour) {
  if (typeof colour === 'string' && /^#[0-9a-f]{6}$/i.test(colour)) node.style.setProperty('--swatch', colour);
  else node.style.removeProperty('--swatch');
}

// Reuse existing elements so focus, scroll and pictures survive each update.
function sync(parent, items, keyOf, create, update) {
  parent.nodesByKey ??= new Map();
  const old = parent.nodesByKey;
  const next = new Map();
  let position = parent.firstElementChild;
  for (const item of items) {
    let key = keyOf(item);
    while (next.has(key)) key += '#';
    const node = old.get(key) ?? create(item);
    next.set(key, node);
    update(node, item);
    if (node === position) position = node.nextElementSibling;
    else parent.insertBefore(node, position);
  }
  for (const [key, node] of old) if (next.get(key) !== node) node.remove();
  parent.nodesByKey = next;
}

const text = (value) => (typeof value === 'string' || typeof value === 'number' ? String(value).trim() : '');
const isObject = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);
const listOf = (value) => (Array.isArray(value) ? value.filter(isObject) : []);
const count = (items, status) => items.filter((item) => item.status === status).length;
const plural = (number, word) => `${number} ${word}${number === 1 ? '' : 's'}`;
const clock = (date) => date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' });

function parseTime(value) {
  const date = new Date(text(value) || NaN);
  return Number.isNaN(date.getTime()) ? null : date;
}

function ago(date) {
  const seconds = Math.round((Date.now() - date) / 1000);
  if (seconds < -60) return date.toLocaleString();
  if (seconds < 60) return 'just now';
  if (seconds < 3600) return `${Math.floor(seconds / 60)} min ago`;
  if (seconds < 86400) return `${plural(Math.floor(seconds / 3600), 'hour')} ago`;
  return date.toLocaleDateString([], { day: 'numeric', month: 'short', year: 'numeric' });
}

// ---------- turning the files into what we show ----------

function buildRobots() {
  const status = files.model_status?.data ?? {};
  const { models, renders } = versions.robots;
  const listed = listOf(files.robots?.data).filter((robot) => text(robot.id));
  const known = new Set(listed.map((robot) => robot.id));
  const extras = new Set([...Object.keys(status), ...Object.keys(models), ...Object.keys(renders)]);
  const all = [
    ...listed.map((robot) => ({ info: robot, listed: true })),
    ...[...extras].filter((id) => !known.has(id)).sort().map((id) => ({ info: { id }, listed: false })),
  ];
  return all.map(({ info, listed: isListed }) => ({
    ...buildItem('robots', info, status),
    listed: isListed,
    rarity: text(info.rarity),
    biome: text(info.biome),
    about: text(info.concept),
  }));
}

// Plot designs and biomes. Biomes simply have no `why` and are never recommended.
function buildScenes(kind, list, status) {
  return listOf(list?.data).filter((plot) => text(plot.id)).map((plot) => ({
    ...buildItem(kind, plot, status?.data ?? {}),
    about: text(plot.idea),
    why: text(plot.why),
    highlights: Array.isArray(plot.highlights) ? plot.highlights.map(text).filter(Boolean) : [],
    recommended: plot.recommended === true,
  }));
}

function buildCores() {
  const status = files.core_status?.data ?? {};
  return listOf(files.cores?.data).filter((core) => text(core.id)).map((core) => {
    const rarity = text(core.rarity);
    return {
      ...buildItem('cores', core, status),
      rarity,
      about: text(core.idea),
      becomes: robots.filter((robot) => robot.listed && rarity && robot.rarity === rarity).map((robot) => robot.name),
    };
  });
}

const findRarity = (id) => listOf(files.rarities?.data).find((rarity) => text(rarity.id) === id);

// What robots, cores, plots and biomes have in common. `kind` is also the folder name.
function buildItem(kind, info, status) {
  const id = text(info.id);
  const progress = Object.hasOwn(status, id) ? status[id] : undefined;
  const reported = isObject(progress) ? progress.status : progress === undefined ? 'pending' : 'unknown';
  const { models, renders } = versions[kind];
  return {
    kind, id, info,
    progress: isObject(progress) ? progress : {},
    status: Object.hasOwn(ROBOT_STATUS, reported) ? reported : 'unknown',
    name: text(info.name) || id,
    model: Object.hasOwn(models, id) ? models[id] : null,
    render: Object.hasOwn(renders, id) ? renders[id] : null,
  };
}

function buildGroups() {
  const order = (rarity) => (typeof rarity.order === 'number' ? rarity.order : Infinity);
  const rarities = listOf(files.rarities?.data).filter((rarity) => text(rarity.id));
  rarities.sort((a, b) => (order(a) === order(b) ? 0 : order(a) - order(b)));
  const groups = new Map(rarities.map((rarity) => [text(rarity.id), {
    id: text(rarity.id), name: text(rarity.name) || text(rarity.id), colour: rarity.color, about: text(rarity.description), robots: [],
  }]));
  for (const robot of robots) {
    const id = robot.listed ? robot.rarity : '?';
    if (!groups.has(id)) {
      groups.set(id, { id, name: id === '?' ? 'Not in the robot list' : id || 'No rarity set', robots: [] });
    }
    groups.get(id).robots.push(robot);
  }
  return [...groups.values()];
}

// ---------- header, totals and notices ----------

function showConnection() {
  const state = connected === null ? 'connecting' : connected ? 'live' : 'offline';
  $('connection').dataset.state = state;
  setIcon($('connection').querySelector('svg'), { connecting: 'pending', live: 'done', offline: 'failed' }[state]);
  setText($('connection-word'), { connecting: 'Connecting', live: 'Live', offline: 'Disconnected' }[state]);
  setText($('updated'), lastUpdate ? `Last updated ${clock(lastUpdate)}` : 'No information received yet');
  const offline = $('offline');
  if (state === 'offline' && offline.hidden) {
    const lead = lastUpdate
      ? `The progress server has stopped. What you see below is from ${clock(lastUpdate)} and may be out of date. `
      : 'The progress server is not answering, so there is nothing to show yet. ';
    offline.replaceChildren(`${lead}To start it again, run this in the project folder: `,
      el('code', '', 'python3 dashboard/serve.py'), ' This page reconnects by itself.');
  }
  offline.hidden = state !== 'offline';
}

function showNotices() {
  const problems = Object.entries(files)
    .filter(([, file]) => file.state === 'unreadable' || (file.state === 'missing' && file.data !== null));
  sync($('notices'), problems, ([key]) => key, () => el('li'), (node, [key, file]) => {
    const what = file.state === 'missing'
      ? `The ${FILE_LABELS[key]} file (${file.file}) is missing.`
      : `The ${FILE_LABELS[key]} file (${file.file}) can't be read right now. It may still be saving.`;
    const since = file.modified ? ` from ${clock(new Date(file.modified * 1000))}` : '';
    setText(node, file.data === null ? what : `${what} Showing the last good version${since}.`);
  });
}

function showTotal(kind, items, available, word, parts) {
  const done = count(items, 'done');
  const bar = $(`${kind}-bar`);
  setText($(`${kind}-count`), available ? `${done} of ${items.length} done` : 'No list yet');
  bar.max = Math.max(items.length, 1);
  bar.value = available ? done : 0;
  const details = parts.map(([status, label]) => [count(items, status), label])
    .filter(([number]) => number).map(([number, label]) => `${number} ${label}`);
  setText($(`${kind}-detail`), available ? details.join(', ') || (items.length ? `All ${word} done` : '') : '');
}

// ---------- robots ----------

function statusLabel(className = 'status') {
  const node = el('span', className);
  node.append(icon('pending'), el('span'));
  return node;
}

function setStatus(node, status, labels) {
  node.dataset.status = status;
  setIcon(node.querySelector('svg'), status);
  setText(node.querySelector('span'), labels[status]);
}

function createThumb() {
  const thumb = el('span', 'thumb');
  const picture = el('img');
  picture.alt = '';
  picture.addEventListener('error', () => {
    thumb.failed = picture.dataset.version;
    updateThumb(thumb, thumb.item);
  });
  const waiting = el('span', 'waiting');
  waiting.append(el('b'), el('span'));
  thumb.append(picture, waiting);
  return thumb;
}

function updateThumb(thumb, item) {
  thumb.item = item;
  const picture = thumb.querySelector('img');
  const waiting = thumb.querySelector('.waiting');
  const version = item.render && `${item.render}.${retryRound}`;
  const usable = Boolean(version) && thumb.failed !== version;
  if (usable && picture.dataset.version !== version) {
    picture.dataset.version = version;
    picture.src = pictureUrl(item);
  }
  picture.hidden = !usable;
  waiting.hidden = usable;
  const reason = item.render ? "Picture can't be opened yet"
    : { pending: 'Not built yet', building: 'Being built now', failed: 'Building failed' }[item.status] ?? 'No picture yet';
  setText(waiting.querySelector('b'), reason);
  setText(waiting.querySelector('span'), item.about || 'No description yet.');
}

function pictureUrl(item) {
  return `/${item.kind}/renders/${encodeURIComponent(item.id)}.png?v=${item.render}.${retryRound}`;
}

// One card for a robot or a core. The last two lines are only used by cores.
function createCard({ kind, id }) {
  const item = el('li');
  const card = el('button', 'robot');
  card.type = 'button';
  const info = el('span', 'info');
  const meta = el('span', 'meta');
  if (kind === 'cores') meta.append(el('span', 'swatch'), ' ');
  meta.append(el('span', 'meta-text'));
  info.append(el('span', 'name'), meta, statusLabel());
  if (kind === 'cores') info.append(el('span', 'idea'), el('span', 'becomes'));
  card.append(createThumb(), info);
  card.addEventListener('click', () => openDetail(kind, id));
  item.append(card);
  return item;
}

function updateCard(node, item) {
  updateThumb(node.querySelector('.thumb'), item);
  setText(node.querySelector('.name'), item.name);
  setStatus(node.querySelector('.status'), item.status, ROBOT_STATUS);
  if (item.kind === 'cores') {
    const rarity = findRarity(item.rarity);
    setSwatch(node, rarity?.color);
    setText(node.querySelector('.meta-text'), `Rarity: ${text(rarity?.name) || item.rarity || 'not set'}`);
    setText(node.querySelector('.idea'), item.about || 'No description yet.');
    setText(node.querySelector('.becomes'), `Can become: ${becomesText(item)}`);
  } else {
    setText(node.querySelector('.meta-text'), item.biome || 'No biome set');
  }
}

function becomesText(core) {
  if (!files.robots?.data) return 'the robot list is not ready yet';
  return core.becomes.join(', ') || 'no robots of this rarity yet';
}

function createGroup() {
  const section = el('section', 'rarity');
  const head = el('div', 'rarity-head');
  head.append(el('span', 'swatch'), el('h3'), el('p'));
  section.append(head, el('p', 'about'), el('ul', 'robots'));
  return section;
}

function showRobots() {
  const groups = buildGroups();
  const inRarity = robots.filter((robot) => !rarityFilter || (robot.listed ? robot.rarity : '?') === rarityFilter);

  const select = $('rarity-filter');
  const options = [{ id: '', name: 'All rarities' }, ...groups.filter((group) => group.id)];
  if (rarityFilter && !options.some((option) => option.id === rarityFilter)) {
    options.push({ id: rarityFilter, name: rarityFilter });
  }
  if (!select.nodesByKey) select.replaceChildren();
  sync(select, options, (option) => option.id, () => el('option'), (node, option) => {
    if (node.value !== option.id || !node.hasAttribute('value')) node.value = option.id;
    setText(node, option.name);
  });
  select.value = rarityFilter;

  const chips = ['', ...Object.keys(ROBOT_STATUS)]
    .filter((status) => status !== 'unknown' || statusFilter === status || count(robots, status));
  sync($('status-filter'), chips, (status) => status, (status) => {
    const chip = el('button');
    chip.type = 'button';
    if (status) chip.append(icon(status));
    chip.append(el('span'));
    chip.addEventListener('click', () => { statusFilter = status; showRobots(); });
    return chip;
  }, (chip, status) => {
    chip.setAttribute('aria-pressed', String(statusFilter === status));
    const number = status ? count(inRarity, status) : inRarity.length;
    setText(chip.querySelector('span'), `${status ? ROBOT_STATUS[status] : 'All'} (${number})`);
  });

  const visible = groups
    .filter((group) => !rarityFilter || group.id === rarityFilter)
    .map((group) => ({ ...group, shown: group.robots.filter((robot) => !statusFilter || robot.status === statusFilter) }))
    .filter((group) => group.shown.length);
  sync($('robot-groups'), visible, (group) => group.id, createGroup, (section, group) => {
    setSwatch(section, group.colour);
    setText(section.querySelector('h3'), group.name);
    setText(section.querySelector('p'), `${count(group.robots, 'done')} of ${group.robots.length} done`);
    setText(section.querySelector('.about'), group.about ?? '');
    sync(section.querySelector('ul'), group.shown, (robot) => robot.id, createCard, updateCard);
  });

  const empty = $('robots-empty');
  empty.hidden = visible.length > 0;
  let message = 'No robots match these filters.';
  if (!robots.length) {
    message = files.robots?.data
      ? 'The robot list is empty. Robots will appear here when they are added.'
      : 'The robot list has not been written yet. Robots will appear here by themselves when it is ready.';
  }
  setText(empty, message);
}

// ---------- power cores ----------

function showCores() {
  $('cores-empty').hidden = cores.length > 0;
  setText($('cores-empty'), files.cores?.data
    ? 'The list of power cores is empty.'
    : 'The power cores have not been written yet. They will appear here by themselves when they are ready.');
  sync($('core-cards'), cores, (core) => core.id, createCard, updateCard);
}

// ---------- plot designs ----------

let savingId = null;
let choiceProblem = null;      // { id, message } when the last choice was not saved
let choiceRound = 0;           // lets us ignore an update that was sent before a choice was saved

const chosenId = () => text(files.plot_choice?.data?.id);

async function choosePlot(id) {
  if (savingId !== null || chosenId() === id) return;
  savingId = id;
  choiceProblem = null;
  show();
  let message = null;
  try {
    const response = await fetch('/api/plot-choice', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id }),
      signal: AbortSignal.timeout(8000),
    });
    const answer = await response.json().catch(() => ({}));
    if (response.ok && answer.id === id) {
      files.plot_choice = { ...files.plot_choice, state: 'ok', data: answer };
    } else {
      message = `Your choice was not saved. ${text(answer.error) || 'The progress server gave an unexpected answer.'}`;
    }
  } catch (error) {
    message = "Couldn't confirm that your choice was saved, because the progress server isn't answering. Please try again when the page says Live.";
  }
  choiceRound += 1;
  savingId = null;
  choiceProblem = message && { id, message };
  show();
}

function createChoose(node) {
  const button = el('button');
  button.type = 'button';
  button.addEventListener('click', () => {
    if (button.getAttribute('aria-disabled') !== 'true') choosePlot(node.plotId);
  });
  const problem = el('p', 'problem');
  problem.setAttribute('role', 'alert');
  node.append(button, el('p', 'hint'), problem);
  return node;
}

function updateChoose(node, plot) {
  if (!node.firstElementChild) createChoose(node);
  node.plotId = plot.id;
  const chosen = chosenId() === plot.id;
  const ready = plot.status === 'done' && Boolean(plot.model);
  const button = node.querySelector('button');
  setText(button, savingId === plot.id ? 'Saving...' : chosen ? 'This is your choice' : 'Choose this design');
  button.disabled = !ready && !chosen;
  button.setAttribute('aria-disabled', String(chosen || savingId !== null));
  const hint = node.querySelector('.hint');
  setText(hint, 'You can choose this once its 3D model is done.');
  hint.hidden = ready || chosen;
  setText(node.querySelector('.problem'), choiceProblem?.id === plot.id ? choiceProblem.message : '');
}

// One large card for a plot design or a biome. Only plots can be recommended or chosen.
function createScene({ kind, id }) {
  const card = el('li', 'plot');
  const thumb = createThumb();
  const open = el('button', 'open');
  open.type = 'button';
  for (const node of [thumb, open]) node.addEventListener('click', () => openDetail(kind, id));
  const body = el('div', 'body');
  const tags = el('div', 'tags');
  tags.append(statusLabel());
  const actions = el('div', 'actions');
  actions.append(open);
  if (kind === 'plots') {
    tags.append(el('span', 'badge pick', "Claude's pick"), el('span', 'badge chosen', 'Your choice'));
    actions.append(createChoose(el('div', 'choose')));
  }
  body.append(el('h3'), tags, el('p', 'idea'), el('p', 'why'), el('ul', 'highlights'), actions);
  card.append(thumb, body);
  return card;
}

function updateScene(card, plot) {
  updateThumb(card.querySelector('.thumb'), plot);
  setText(card.querySelector('h3'), plot.name);
  setStatus(card.querySelector('.status'), plot.status, ROBOT_STATUS);
  setText(card.querySelector('.idea'), plot.about || 'No description yet.');
  setText(card.querySelector('.why'), plot.why && `Why: ${plot.why}`);
  card.querySelector('.why').hidden = !plot.why;
  sync(card.querySelector('.highlights'), plot.highlights, (line) => line, () => el('li'), setText);
  const open = card.querySelector('.open');
  const label = plot.status === 'done' && plot.model ? 'View in 3D' : 'View details';
  setText(open, label);
  open.setAttribute('aria-label', `${label}: ${plot.name}`);
  if (plot.kind !== 'plots') return;
  const chosen = chosenId() === plot.id;
  card.dataset.chosen = String(chosen);
  card.querySelector('.pick').hidden = !plot.recommended;
  card.querySelector('.badge.chosen').hidden = !chosen;
  updateChoose(card.querySelector('.choose'), plot);
}

function showPlots() {
  if (choiceProblem && chosenId() === choiceProblem.id) choiceProblem = null;
  const id = chosenId();
  const chosen = plots.find((plot) => plot.id === id);
  const date = parseTime(files.plot_choice?.data?.updated);
  const summary = $('plot-choice');
  summary.hidden = !plots.length && !id;
  summary.dataset.chosen = String(Boolean(chosen));
  setText(summary, chosen ? `Your choice: ${chosen.name}${date ? ` (chosen ${date.toLocaleString()})` : ''}`
    : id ? `You chose "${id}", but that design is no longer in the list.`
      : files.plot_choice?.state === 'unreadable' ? "Your saved choice can't be read right now."
        : "You haven't chosen a design yet. Claude's pick is only a suggestion.");
  $('plots-empty').hidden = plots.length > 0;
  setText($('plots-empty'), files.plots?.data
    ? 'The list of plot designs is empty.'
    : 'The plot designs have not been written yet. They will appear here by themselves when they are ready.');
  sync($('plot-cards'), plots, (plot) => plot.id, createScene, updateScene);
}

// ---------- biomes ----------

function showBiomes() {
  $('biomes-empty').hidden = biomes.length > 0;
  setText($('biomes-empty'), files.biomes?.data
    ? 'The list of biomes is empty.'
    : 'The biomes have not been written yet. They will appear here by themselves when they are ready.');
  sync($('biome-cards'), biomes, (biome) => biome.id, createScene, updateScene);
}

// ---------- tasks ----------

function buildTasks() {
  return listOf(files.tasks?.data).map((task) => ({
    ...task, status: Object.hasOwn(TASK_STATUS, task.status) ? task.status : 'unknown',
  }));
}

function showTasks(tasks) {
  const available = Boolean(files.tasks?.data);
  $('tasks-empty').hidden = tasks.length > 0;
  setText($('tasks-empty'), available
    ? 'The task list is empty.'
    : 'The task list has not been written yet. Tasks will appear here by themselves when it is ready.');
  const columns = tasks.length ? Object.keys(TASK_STATUS).filter((s) => s !== 'unknown' || count(tasks, s)) : [];
  sync($('task-columns'), columns, (status) => status, (status) => {
    const column = el('section', 'column');
    const head = el('h3', 'column-head status');
    head.dataset.status = status;
    head.append(icon(status), el('span', '', TASK_STATUS[status]), el('span', 'number'));
    column.append(head, el('p', 'none', EMPTY_COLUMN[status] ?? ''), el('ul'));
    return column;
  }, (column, status) => {
    const mine = tasks.filter((task) => task.status === status);
    setText(column.querySelector('.number'), String(mine.length));
    column.querySelector('.none').hidden = mine.length > 0;
    sync(column.querySelector('ul'), mine, (task) => text(task.id), () => {
      const item = el('li', 'task');
      const meta = el('p', 'meta');
      meta.append(el('span'), el('time'));
      item.append(el('p', 'title'), el('p', 'note'), meta);
      return item;
    }, (item, task) => {
      setText(item.querySelector('.title'), text(task.title) || text(task.id) || 'Untitled task');
      setText(item.querySelector('.note'), text(task.note));
      item.querySelector('.note').hidden = !text(task.note);
      const facts = [text(task.group), `Owner: ${text(task.owner) || 'nobody yet'}`].filter(Boolean);
      setText(item.querySelector('.meta span'), `${facts.join(' · ')} · `);
      const time = item.querySelector('time');
      const date = parseTime(task.updated);
      setText(time, date ? `Changed ${ago(date)}` : 'No time given');
      if (date) {
        time.dateTime = date.toISOString();
        time.title = date.toLocaleString();
      }
    });
  });
}

// ---------- one robot, core, plot or biome, with its 3D view ----------

const detail = $('detail');
let openId = null;
let openKind = null;
let viewer = null;
let viewerPromise = null;
let spinning = false;
let shown = null;              // model version on screen
let loading = null;            // model version being loaded
let failures = 0;
let failedVersion = null;

function setSpin(on) {
  spinning = on;
  viewer?.setSpin(on);
  $('spin').setAttribute('aria-pressed', String(on));
  setText($('spin'), on ? 'Stop spinning' : 'Spin');
}

function getViewer() {
  viewerPromise ??= import('/viewer.js')
    .then(({ createViewer }) => { viewer = createViewer($('canvas-holder')); return viewer; })
    .catch((error) => { viewerPromise = null; throw error; });
  return viewerPromise;
}

function openDetail(kind, id) {
  openKind = kind;
  openId = id;
  shown = loading = failedVersion = null;
  failures = 0;
  setSpin(!reducedMotion.matches);
  showDetail();
  detail.showModal();
}

detail.addEventListener('close', () => {
  if (detail.open) return;     // this event arrives late; something else has been opened since
  openId = null;
  viewer?.stop();
  viewer?.clear();
  $('canvas-holder').hidden = true;
});
detail.addEventListener('click', (event) => { if (event.target === detail) detail.close(); });
$('detail-close').addEventListener('click', () => detail.close());
$('spin').addEventListener('click', () => setSpin(!spinning));
$('reset-view').addEventListener('click', () => viewer?.resetView());

// Also used for cores, which have no biome or features but can become robots.
function robotFacts(robot) {
  const { info } = robot;
  const rarity = findRarity(robot.rarity);
  return [
    ['Rarity', text(rarity?.name) || robot.rarity, rarity?.color],
    ['Can become', robot.kind === 'cores' ? becomesText(robot) : ''],
    ['Biome', robot.biome ?? ''],
    ['Height', info.height_studs ? `${text(info.height_studs)} studs` : ''],
    ['Special features', Array.isArray(info.features) ? info.features.map(text).filter(Boolean) : []],
    ...['primary', 'secondary', 'glow'].map((name) => {
      const colour = isObject(info.colors) ? text(info.colors[name]) : '';
      return [`${name[0].toUpperCase()}${name.slice(1)} colour`, colour, colour];
    }),
  ];
}

function sceneFacts(plot) {
  return [
    ["Claude's pick", plot.recommended ? 'Yes, this is the one Claude suggests' : ''],
    ['Why', plot.why],
    ['Highlights', plot.highlights],
  ];
}

const isScene = (item) => item.kind === 'plots' || item.kind === 'biomes';

function showFacts(item) {
  const { progress } = item;
  const updated = parseTime(progress.updated);
  const rows = [
    ['Status', ROBOT_STATUS[item.status]],
    ['Note', text(progress.note)],
    ...(isScene(item) ? sceneFacts(item) : robotFacts(item)),
    ['Triangles', progress.triangles ? Number(progress.triangles).toLocaleString() : ''],
    ['Changed', updated ? `${ago(updated)} (${updated.toLocaleString()})` : ''],
  ].filter(([, value]) => value.length);
  const list = $('detail-facts');
  const signature = JSON.stringify(rows);
  if (list.dataset.signature === signature) return;
  list.dataset.signature = signature;
  list.replaceChildren(...rows.flatMap(([label, value, colour]) => {
    const dd = el('dd');
    if (colour) {
      const swatch = el('span', 'swatch');
      setSwatch(swatch, colour);
      dd.append(swatch, ' ');
    }
    if (Array.isArray(value)) {
      const items = el('ul');
      items.append(...value.map((item) => el('li', '', item)));
      dd.append(items);
    } else dd.append(value);
    return [el('dt', '', label), dd];
  }));
}

function showDetail() {
  const item = ({ robots, cores, plots, biomes }[openKind] ?? []).find(({ id }) => id === openId);
  $('detail-choose').hidden = openKind !== 'plots' || !item;
  if (!item) {
    setText($('stage-message'), 'This is no longer in the list.');
    return;
  }
  setText($('detail-name'), item.name);
  setText($('detail-concept'), item.about || 'No description yet.');
  if (item.kind === 'plots') updateChoose($('detail-choose'), item);
  showFacts(item);
  showStage(item);
}

function showStage(item) {
  const wanted = item.status === 'done' ? item.model : null;
  const version = wanted && `${wanted}.${retryRound}`;
  if (!wanted) {
    if (shown || loading) { viewer?.stop(); viewer?.clear(); }
    shown = loading = null;
  }
  const visible3d = Boolean(shown);
  $('canvas-holder').hidden = !visible3d;
  $('stage-controls').hidden = !visible3d;
  const picture = $('detail-picture');
  const showPicture = !visible3d && Boolean(item.render);
  if (showPicture) {
    const source = pictureUrl(item);
    if (picture.getAttribute('src') !== source) picture.src = source;
  }
  picture.hidden = !showPicture || picture.dataset.failed === picture.getAttribute('src');

  if (!wanted) {
    setText($('stage-message'), {
      pending: 'Not built yet. The 3D view will appear here when it is done.',
      building: 'Being built now. The 3D view will appear here when it is done.',
      failed: 'Building this failed, so there is no 3D view.',
      done: 'This is marked done, but its 3D file is not there.',
      unknown: 'The status is not clear, so there is no 3D view.',
    }[item.status]);
    return;
  }
  if (shown === version || loading === version || (failedVersion === version && failures >= 3)) return;
  loadModel(item, version);
}

async function loadModel(item, version) {
  const id = item.id;
  const current = () => openId === id && openKind === item.kind && loading === version;
  loading = version;
  if (!shown && failedVersion !== version) setText($('stage-message'), 'Loading the 3D model...');
  let view;
  try {
    view = await getViewer();
  } catch (error) {
    if (!current()) return;
    loading = null;
    failedVersion = version;
    failures = 3;
    setText($('stage-message'), "This browser couldn't start the 3D view.");
    return;
  }
  if (!current()) return;
  try {
    const keepView = Boolean(shown);
    const url = `/${item.kind}/models/${encodeURIComponent(id)}.glb?v=${version}`;
    if (!await view.load(url, { keepView, land: isScene(item) }) || !current()) return;
    shown = version;
    failedVersion = null;
    failures = 0;
    loading = null;
    $('canvas-holder').hidden = false;
    $('stage-controls').hidden = false;
    $('detail-picture').hidden = true;
    setText($('stage-message'), '');
    view.setLabel(`3D view of ${item.name}. Use the arrow keys to turn it and plus or minus to zoom.`);
    view.setSpin(spinning);
    view.start();
    if (!keepView) requestAnimationFrame(() => view.resetView());
  } catch (error) {
    if (!current()) return;
    failures = failedVersion === version ? failures + 1 : 1;
    failedVersion = version;
    loading = null;
    setText($('stage-message'), shown
      ? "The newest 3D file can't be opened yet. Showing the one before it."
      : "The 3D file can't be opened. It may still be saving; this will try again when the file changes.");
  }
}

$('detail-picture').addEventListener('error', (event) => {
  event.target.dataset.failed = event.target.getAttribute('src');
  event.target.hidden = true;
});

// ---------- updates ----------

function announceChanges() {
  const items = [...robots, ...cores, ...plots, ...biomes];
  const keyOf = (item) => `${item.kind}/${item.id}`;
  if (previousStatus) {
    const changed = items.filter((item) => (previousStatus.get(keyOf(item)) ?? item.status) !== item.status);
    if (changed.length) {
      setText($('announcer'), changed.map((item) => `${item.name}: ${ROBOT_STATUS[item.status]}`).join('. '));
    }
  }
  previousStatus = new Map(items.map((item) => [keyOf(item), item.status]));
}

function show() {
  robots = buildRobots();
  plots = buildScenes('plots', files.plots, files.plot_status);
  biomes = buildScenes('biomes', files.biomes, files.biome_status);
  cores = buildCores();
  const tasks = buildTasks();
  showNotices();
  showTotal('models', robots.filter((robot) => robot.listed), Boolean(files.robots?.data), 'models',
    [['building', 'being built'], ['failed', 'failed'], ['pending', 'pending'], ['unknown', 'unknown']]);
  showTotal('tasks', tasks, Boolean(files.tasks?.data), 'tasks',
    [['in_progress', 'in progress'], ['blocked', 'blocked'], ['pending', 'pending'], ['unknown', 'unknown']]);
  showRobots();
  showCores();
  showPlots();
  showBiomes();
  showTasks(tasks);
  showMoving();
  if (openId !== null) showDetail();
  announceChanges();
}

async function update() {
  const round = choiceRound;
  let state;
  try {
    const response = await fetch('/api/state', { cache: 'no-store', signal: AbortSignal.timeout(8000) });
    if (!response.ok) throw new Error(`Server answered ${response.status}`);
    state = await response.json();
  } catch (error) {
    connected = false;
    showConnection();
    return;
  }
  if (connected === false) retryRound += 1;
  connected = true;
  lastUpdate = new Date(state.time * 1000);
  for (const [key, file] of Object.entries(state.files)) {
    if (key === 'plot_choice' && (savingId !== null || round !== choiceRound)) continue;
    // The server forgets its last good copy when restarted; this page still has one.
    // A missing choice file is different: it means nothing is chosen.
    const cleared = key === 'plot_choice' && file.state === 'missing';
    if (!cleared && file.data === null && files[key]?.data) {
      file.data = files[key].data;
      file.modified = files[key].modified;
    }
    files[key] = file;
  }
  versions.robots = { models: state.models, renders: state.renders };
  versions.plots = { models: state.plot_models, renders: state.plot_renders };
  versions.cores = { models: state.core_models ?? {}, renders: state.core_renders ?? {} };
  guardModels = state.guard_models ?? {};
  versions.biomes = { models: state.biome_models ?? {}, renders: state.biome_renders ?? {} };
  showConnection();
  show();
}

let timer = null;
let updating = false;
async function poll() {
  if (updating) return;
  updating = true;
  clearTimeout(timer);
  try {
    await update();
  } finally {
    updating = false;
    timer = setTimeout(poll, POLL_MS);
  }
}

// ---------- pages with many moving robots: Movement and Guards ----------

const setPressed = (button, on) => button.setAttribute('aria-pressed', String(on));

// id: start of the element names. sizes: see moves.js. list(): the robots to show, sorted, and
// the buttons to choose from, or nothing while they aren't known yet.
function movingPage(id, sizes, list) {
  let view = null;             // promise of the 3D view
  let shown = '';
  const start = async () => {
    const { createMoves } = await import('/moves.js');
    const made = createMoves($(`${id}-holder`), sizes);
    const toggle = (name, apply) => $(`${id}-${name}`).addEventListener('click', (event) => {
      const on = event.currentTarget.getAttribute('aria-pressed') !== 'true';
      setPressed(event.currentTarget, on);
      apply(on);
    });
    toggle('slow', (on) => made.setSpeed(on ? 0.3 : 1));
    toggle('pause', (on) => made.setPlaying(!on));
    if (reducedMotion.matches) $(`${id}-pause`).click();
    return made;
  };
  const choices = (made, kinds) => $(`${id}-kinds`).replaceChildren(...['All', ...kinds].map((kind) => {
    const button = el('button', '', kind);
    button.type = 'button';
    setPressed(button, kind === 'All');
    button.addEventListener('click', () => {
      for (const other of $(`${id}-kinds`).children) setPressed(other, other === button);
      made.focus(kind);
    });
    return button;
  }));
  return async (open) => {
    if (!open) {
      view?.then((made) => made.stop(), () => {});
      return;
    }
    try {
      const found = await list();
      if (!found?.robots.length) return;
      const signature = found.robots.map((robot) => robot.url).join();
      const isNew = signature !== shown;
      shown = signature;
      view ??= start();
      const made = await view;
      if (!location.hash.startsWith(`#${id}`)) return;   // another page was opened meanwhile
      made.start();
      if (!isNew) return;
      setText($(`${id}-message`), 'Loading the robots...');
      choices(made, found.kinds);
      made.focus('All');
      const failed = await made.show(found.robots);
      setText($(`${id}-message`), failed.length ? `Could not load: ${failed.join(', ')}` : '');
    } catch (error) {
      console.error(error);
      shown = '';
      view = null;
      $(`${id}-holder`).replaceChildren();
      setText($(`${id}-message`), "The 3D view couldn't start. Try reloading the page.");
    }
  };
}

const KINDS = ['Walk', 'Crawl', 'Roll', 'Slither', 'Hop', 'Fly', 'Swim', 'Spin'];
let kindsFor = '';
let kinds = {};
const showMoves = movingPage('moves', {}, async () => {
  const ready = robots.filter((robot) => robot.status === 'done' && robot.model);
  const versions = ready.map((robot) => `${robot.id}:${robot.model}`).join();
  if (versions !== kindsFor) {
    kinds = await (await fetch('/robots/moves.json', { cache: 'no-store' })).json();
    kindsFor = versions;
  }
  return {
    kinds: KINDS,
    robots: KINDS.flatMap((kind) => ready.filter(({ id }) => kinds[id] === kind).map(({ id, name, model }) => (
      { id, name, kind, url: `/robots/models/${encodeURIComponent(id)}.glb?v=${model}` }))),
  };
});

// Guards are shown at half their size in the game, so a player is 2.5 tall
let guardModels = {};
const showGuards = movingPage('guards', { step: 21, tile: 18, row: 36, tall: 20, columns: 5, player: 2.5 }, async () => {
  const guards = (Array.isArray(files.guards?.data) ? files.guards.data : []).filter(isObject);
  const row = (suffix, state) => guards.filter(({ id }) => guardModels[`${id}${suffix}`]).map(({ id, name }) => (
    { id, name: text(name), kind: text(name), caption: `${text(name)} · ${state}`, url: `/guards/models/${encodeURIComponent(id)}${suffix}.glb?v=${guardModels[`${id}${suffix}`]}` }));
  $('guard-facts').replaceChildren(...guards.map((guard) => {
    const item = el('li');
    item.append(el('h3', '', text(guard.name)), el('p', 'detail', `${text(guard.biome)} · Power ${Number(guard.power).toLocaleString()} · ${text(guard.height_studs)} studs tall`), el('p', '', text(guard.about)));
    return item;
  }));
  return { kinds: guards.map(({ name }) => text(name)), robots: [...row('-sleep', 'Asleep'), ...row('', 'Awake')] };
});

function showMoving() {
  showMoves(location.hash === '#moves');
  showGuards(location.hash === '#guards');
}

function showPage() {
  const pages = ['robots', 'moves', 'cores', 'plots', 'biomes', 'guards', 'tasks'];
  const page = pages.find((name) => location.hash === `#${name}`) ?? 'robots';
  for (const name of pages) {
    $(`view-${name}`).hidden = name !== page;
    if (name === page) $(`nav-${name}`).setAttribute('aria-current', 'page');
    else $(`nav-${name}`).removeAttribute('aria-current');
  }
  showMoving();
}

$('rarity-filter').addEventListener('change', (event) => {
  rarityFilter = event.target.value;
  showRobots();
});
addEventListener('hashchange', showPage);
document.addEventListener('visibilitychange', () => { if (!document.hidden) poll(); });
showPage();
poll();
