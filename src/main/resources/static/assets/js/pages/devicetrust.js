'use strict';
(() => {
  const root = '/v1/admin/devicetrust';
  const $ = id => document.getElementById(id);
  let version = 0, lastTenant = '', lastDevice = '', lastAudit = '', historyDevice = '', historyBefore = '';
  let csrf = null;
  const text = (tag, value) => { const el = document.createElement(tag); el.textContent = value ?? ''; return el; };
  const notice = message => { $('notice').textContent = message; };
  const base = () => {
    if (!$('tenant').value) throw new Error('Select an installation first.');
    return root + '/installations/' + encodeURIComponent($('tenant').value);
  };
  async function api(path, method = 'GET', body) {
    if (method !== 'GET' && !csrf) {
      const response = await fetch('/auth/csrf', { credentials: 'same-origin', cache: 'no-store' });
      if (!response.ok) throw new Error('Sign in again to continue.');
      const data = await response.json();
      csrf = { header: data.header_name || data.headerName || 'X-XSRF-TOKEN', token: data.token };
    }
    const headers = { 'Content-Type': 'application/json' };
    if (method !== 'GET') headers[csrf.header] = csrf.token;
    const response = await fetch(path, { method, headers, credentials: 'same-origin', cache: 'no-store', body: body === undefined ? undefined : JSON.stringify(body) });
    if (!response.ok) {
      if (response.status === 403) csrf = null;
      throw new Error(response.status === 409 ? 'The record changed. Refresh and try again.' : response.status === 401 ? 'Sign in as a product operator.' : 'Request failed (' + response.status + '). Check the input or try again.');
    }
    return response.json();
  }
  async function action(work) {
    const buttons = [...document.querySelectorAll('button')];
    buttons.forEach(b => b.disabled = true); notice('Working…');
    try { await work(); notice(''); } catch (error) { notice(error.message); }
    finally { buttons.forEach(b => b.disabled = false); }
  }
  function row(rule = { code: '', penalty: 20, mandatory: true, enabled: true, platforms: ['WINDOWS'], remediation: '' }) {
    const tr = document.createElement('tr');
    ['code', 'penalty', 'mandatory', 'enabled', 'platforms', 'remediation'].forEach(name => {
      const td = document.createElement('td'), input = document.createElement('input');
      input.dataset.field = name; input.setAttribute('aria-label', name);
      if (['mandatory', 'enabled'].includes(name)) { input.type = 'checkbox'; input.checked = rule[name]; }
      else { input.value = name === 'platforms' ? rule[name].join(',') : rule[name]; input.required = true; }
      if (name === 'code') { input.pattern = '[A-Z][A-Z0-9_]{1,63}'; input.maxLength = 64; }
      if (name === 'penalty') { input.type = 'number'; input.min = '0'; input.max = '100'; }
      if (name === 'remediation') input.maxLength = 1000;
      td.append(input); tr.append(td);
    });
    const remove = text('button', 'Remove'); remove.type = 'button'; remove.onclick = () => tr.remove();
    const td = document.createElement('td'); td.append(remove); tr.append(td); $('checks').append(tr);
  }
  function policy() {
    return { expectedVersion: version, passScore: Number($('pass').value), maxAgeSeconds: Number($('age').value),
      checks: [...$('checks').rows].map(tr => Object.fromEntries([...tr.querySelectorAll('input')].map(el => [el.dataset.field,
        el.type === 'checkbox' ? el.checked : el.dataset.field === 'platforms' ? el.value.split(',').map(v => v.trim()) : el.type === 'number' ? Number(el.value) : el.value]))) };
  }
  async function installations() {
    const items = await api(root + '/installations?after=' + encodeURIComponent(lastTenant));
    for (const item of items) {
      const option = text('option', item.name + ' (' + item.tenant_id + ')'); option.value = item.tenant_id;
      option.dataset.description = item.status + ' · Last API use: ' + (item.last_used_at || 'Never'); $('tenant').append(option);
    }
    if (items.length) lastTenant = items.at(-1).tenant_id;
    $('next-tenants').hidden = items.length < 100;
  }
  async function loadDevices(append = false) {
    if (!append) { lastDevice = ''; $('devices').replaceChildren(); }
    const rows = await api(base() + '/devices?subscriberId=' + encodeURIComponent($('subscriber').value) + '&after=' + encodeURIComponent(lastDevice));
    if (!rows.length && !append) $('devices').append(text('p', 'No enrolled devices for this filter.'));
    for (const device of rows) {
      const card = document.createElement('article');
      card.append(text('h3', device.device_label || device.device_id));
      const state = text('p', device.posture_status + ' · Score: ' + (device.score ?? '—')); state.className = 'status ' + device.posture_status; card.append(state);
      card.append(text('p', [device.subscriber_id, device.user_group, device.identity_category, device.platform, device.enrollment_status].join(' · ')));
      card.append(text('p', 'Policy ' + (device.policy_version ?? '—') + ' · Valid until ' + (device.valid_until ?? '—')));
      card.append(text('p', device.reasons || 'No findings'));
      for (const finding of device.findings || []) if (finding.outcome !== 'PASS') card.append(text('p', finding.code + ': ' + finding.remediation));
      const button = text('button', 'Assessment history'); button.onclick = () => action(async () => { historyDevice = device.device_id; historyBefore = ''; $('history-body').textContent = ''; await history(); $('history').showModal(); }); card.append(button);
      $('devices').append(card);
    }
    if (rows.length) lastDevice = rows.at(-1).device_id;
    $('next-devices').hidden = rows.length < 100;
  }
  async function history() {
    const rows = await api(base() + '/devices/' + encodeURIComponent(historyDevice) + '/history' + (historyBefore ? '?before=' + historyBefore : ''));
    $('history-body').textContent += JSON.stringify(rows, null, 2) + '\n';
    if (rows.length) historyBefore = Date.parse(rows.at(-1).collected_at);
    $('history-more').hidden = rows.length < 100;
  }
  async function audit(append = false) {
    if (!append) { lastAudit = ''; $('audit').replaceChildren(); }
    const rows = await api(base() + '/audit' + (lastAudit ? '?before=' + lastAudit : ''));
    for (const item of rows) $('audit').append(text('p', item.created_at + ' · ' + item.event_type + ' · ' + item.actor + ' · ' + item.entity_id));
    if (rows.length) lastAudit = rows.at(-1).id;
    $('next-audit').hidden = rows.length < 100;
  }
  async function credentials() {
    const rows = await api(base() + '/credentials'); $('credentials').replaceChildren();
    for (const item of rows) {
      const p = text('p', item.credential_id + ' · Expires ' + item.expires_at + ' · ' + (item.revoked_at ? 'Revoked' : 'Issued'));
      if (!item.revoked_at) { const b = text('button', 'Revoke'); b.onclick = () => action(async () => { await api(base() + '/credentials/' + item.credential_id + '/revoke', 'POST'); await credentials(); }); p.append(b); }
      $('credentials').append(p);
    }
  }
  $('tenant').onchange = () => action(async () => {
    $('issued').textContent = ''; $('installation-status').textContent = $('tenant').selectedOptions[0].dataset.description || '';
    const p = await api(base() + '/policy'); version = p.version; $('pass').value = p.passScore; $('age').value = p.maxAgeSeconds;
    $('version').textContent = 'Published version: ' + version; $('checks').replaceChildren(); p.checks.forEach(row);
    await credentials(); await loadDevices(); await audit();
    $('policy-history').textContent = JSON.stringify(await api(base() + '/policy/history'), null, 2);
  });
  $('register').onsubmit = event => { event.preventDefault(); action(async () => { await api(root + '/installations', 'POST', { tenantId: $('new-tenant').value, name: $('new-name').value }); $('tenant').replaceChildren(text('option', 'Select installation')); lastTenant = ''; await installations(); $('register').reset(); }); };
  $('rotate').onclick = () => action(async () => { const data = await api(base() + '/credentials', 'POST', { ttlDays: 90, graceSeconds: 300 }); $('issued').textContent = data.tenant_secret; setTimeout(() => $('issued').textContent = '', 60000); await credentials(); });
  $('hide-secret').onclick = () => $('issued').textContent = '';
  $('add-check').onclick = () => row();
  $('policy').onsubmit = event => { event.preventDefault(); action(async () => { const p = await api(base() + '/policy', 'PUT', policy()); version = p.version; $('version').textContent = 'Published version: ' + version + '. Devices must reassess.'; await loadDevices(); await audit(); $('policy-history').textContent = JSON.stringify(await api(base() + '/policy/history'), null, 2); }); };
  $('preview').onclick = () => action(async () => { const checks = JSON.parse($('preview-evidence').value); $('preview-result').textContent = JSON.stringify(await api(root + '/preview', 'POST', { policy: policy(), platform: $('preview-platform').value, checks }), null, 2); });
  $('filter').onsubmit = event => { event.preventDefault(); action(() => loadDevices()); };
  $('next-tenants').onclick = () => action(installations);
  $('next-devices').onclick = () => action(() => loadDevices(true));
  $('next-audit').onclick = () => action(() => audit(true));
  $('history-more').onclick = () => action(history);
  $('close-history').onclick = () => $('history').close();
  action(installations);
})();
