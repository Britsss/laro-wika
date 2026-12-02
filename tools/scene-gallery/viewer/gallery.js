(() => {
  const { scenes, conditions, area, description, websiteUrl } = window.galleryCoverage;
  const workspace = area === 'Teacher workspace' || area === 'Student workspace';
  const byId = new Map(scenes.map(scene => [scene.id, scene]));
  const get = id => document.getElementById(id);
  const roles = get('roles');
  const flow = get('flow');
  const condition = get('condition');
  const search = get('search');
  const viewport = get('viewport');
  const list = get('scenes');
  const detail = get('detail');
  let role = '';
  let current;
  let capture;
  let preferredCaptureId;

  function options(control, values, empty) {
    const previous = control.value;
    control.replaceChildren();
    if (empty) control.add(new Option(empty, ''));
    for (const [value, label] of values) control.add(new Option(label, value));
    if ([...control.options].some(option => option.value === previous)) control.value = previous;
  }

  function filterOptions() {
    const subset = scenes.filter(scene => !role || scene.role === role);
    options(flow, [...new Set(subset.map(scene => scene.flow))].map(value => [value, value]), 'All flows');
    options(condition, [...new Set(subset.filter(scene => !flow.value || scene.flow === flow.value)
      .map(scene => scene.condition))].sort().map(value => [value, value]), 'All conditions');
    for (const button of roles.querySelectorAll('button')) {
      button.setAttribute('aria-pressed', workspace ? button.dataset.tab === flow.value : button.dataset.role === role);
    }
  }

  function matches() {
    const terms = search.value.trim().toLocaleLowerCase().split(/\s+/).filter(Boolean);
    return scenes.filter(scene => {
      const text = [scene.id, scene.title, scene.role, scene.flow, scene.condition, scene.route].join(' ').toLocaleLowerCase();
      return (!role || scene.role === role)
        && (!flow.value || scene.flow === flow.value)
        && (!condition.value || scene.condition === condition.value)
        && terms.every(term => text.includes(term));
    });
  }

  function captureFor(scene, id = preferredCaptureId) {
    return scene.captures.find(item => item.id === id) || scene.captures[0];
  }

  function hashFor(scene, image) {
    return '#' + scene.id + (image.id !== scene.captures[0].id ? '/' + image.id : '');
  }

  function renderList(filtered) {
    get('count').textContent = `${filtered.length} of ${scenes.length} scenes`;
    const fragment = document.createDocumentFragment();
    const groups = new Map();
    for (const scene of filtered) {
      const group = `${scene.role} · ${scene.flow}`;
      if (!groups.has(group)) groups.set(group, []);
      groups.get(group).push(scene);
    }
    for (const [group, entries] of groups) {
      const heading = document.createElement('h3');
      heading.textContent = group;
      fragment.append(heading);
      for (const scene of entries) {
        const link = document.createElement('a');
        link.dataset.scene = scene.id;
        link.className = 'scene-link';
        link.textContent = scene.title;
        const tag = document.createElement('small');
        tag.textContent = scene.condition;
        link.append(tag);
        fragment.append(link);
      }
    }
    list.replaceChildren(fragment);
  }

  function show(scene, view) {
    current = scene;
    capture = scene && captureFor(scene, view);
    detail.hidden = !scene;
    get('empty').hidden = !!scene;
    for (const link of list.querySelectorAll('a')) {
      const destination = byId.get(link.dataset.scene);
      link.href = hashFor(destination, captureFor(destination));
      if (destination === scene) link.setAttribute('aria-current', 'true');
      else link.removeAttribute('aria-current');
    }
    if (!scene) return;
    get('scene-meta').textContent = [scene.role, scene.flow, scene.condition].join(' · ');
    get('scene-title').textContent = scene.title;
    get('route').textContent = scene.route;
    options(viewport, scene.captures.map(item => [item.id, item.label]));
    viewport.value = capture.id;
    get('dimensions').textContent = `${capture.width} × ${capture.height} px`;
    const image = get('screenshot');
    image.width = capture.width;
    image.height = capture.height;
    image.alt = `${scene.title} in Laro’t Wika, ${capture.label}`;
    image.src = capture.path;
    get('full-size').href = capture.path;
    get('image-link').href = capture.path;
    get('evidence').textContent = capture.id.endsWith('-keyboard')
      ? 'Godot render with a simulated keyboard inset. Physical keyboard behavior is unverified.'
      : websiteUrl ? scene.evidence || 'Browser capture of the local teacher portal with fictional data.'
        : scene.simulation ? 'Godot render with fictional data. Service responses or timing may be simulated.' : 'Godot render with fictional data.';
  }

  function refresh(preferred, view, reveal = false) {
    let filtered = matches();
    if (reveal && preferred && !filtered.includes(preferred)) {
      role = '';
      flow.value = '';
      condition.value = '';
      search.value = '';
      filterOptions();
      filtered = matches();
    }
    renderList(filtered);
    const scene = filtered.includes(preferred) ? preferred : filtered[0];
    if (!reveal && scene === current) view = capture?.id;
    show(scene, view);
    const active = list.querySelector('[aria-current="true"]');
    if (reveal && active) list.scrollTop += active.getBoundingClientRect().top - list.getBoundingClientRect().top;
  }

  function restoreLink() {
    const [id, view] = location.hash.slice(1).split('/');
    const scene = byId.get(id);
    refresh(scene, view || scene?.captures[0].id, true);
  }

  function changeFilters() {
    filterOptions();
    refresh(current);
    history.replaceState(null, '', current ? hashFor(current, capture) : '#');
  }

  roles.addEventListener('click', event => {
    const button = event.target.closest('button');
    if (!button) return;
    if (workspace) {
      flow.value = button.dataset.tab;
    } else {
      role = button.dataset.role;
      flow.value = '';
    }
    condition.value = '';
    changeFilters();
  });
  for (const input of [flow, condition]) input.addEventListener('change', changeFilters);
  search.addEventListener('input', changeFilters);
  list.addEventListener('click', event => {
    const link = event.target.closest('a[data-scene]');
    if (!link || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    history.pushState(null, '', link.hash);
    show(byId.get(link.dataset.scene));
    if (matchMedia('(max-width: 720px)').matches) detail.scrollIntoView({ block: 'start' });
  });
  viewport.addEventListener('change', () => {
    preferredCaptureId = viewport.value;
    show(current);
    history.replaceState(null, '', hashFor(current, capture));
  });
  window.addEventListener('hashchange', restoreLink);
  if (description) {
    get('area-title').textContent = area;
    get('area-description').textContent = description;
  }
  const areaLinks = ['account-area', 'teacher-area', 'student-area', 'website-area'].map(get);
  const currentArea = areaLinks.find(link => link.textContent === area);
  for (const link of areaLinks) {
    if (link === currentArea) {
      link.href = 'index.html';
      link.setAttribute('aria-current', 'page');
    } else {
      if (currentArea !== get('account-area')) link.href = '../' + link.getAttribute('href');
      link.removeAttribute('aria-current');
    }
  }
  if (websiteUrl) {
    const websiteLink = get('website-link');
    websiteLink.querySelector('a').href = websiteUrl;
    websiteLink.hidden = false;
    roles.hidden = true;
  }
  if (workspace) {
    get('flow-label').textContent = 'Workspace tab';
    roles.setAttribute('aria-label', 'Filter by workspace tab');
    roles.replaceChildren();
    for (const tab of ['', ...new Set(scenes.map(scene => scene.flow))]) {
      const button = document.createElement('button');
      button.type = 'button';
      button.dataset.tab = tab;
      button.textContent = tab || 'All tabs';
      roles.append(button);
    }
  }
  get('conditions').textContent = conditions;
  filterOptions();
  restoreLink();
})();
