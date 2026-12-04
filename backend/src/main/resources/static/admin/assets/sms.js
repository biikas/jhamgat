// Jhamgat admin SMS centre: live counters, number checks, preview and cost. Served as a file (CSP: script-src 'self').
(function () {
  var form = document.getElementById('sms-form');
  if (!form) return;
  var $ = function (id) { return document.getElementById(id); };
  var maxChars = +form.dataset.maxChars, maxRec = +form.dataset.maxRecipients, users = +form.dataset.users;
  var creditsEl = $('credits'), credits = creditsEl && creditsEl.dataset.credits ? parseFloat(creditsEl.dataset.credits) : null;
  var mode = 'single';
  var fmt = function (n) { return Math.round(n).toLocaleString('en-US'); };

  function normalise(s) {
    var d = String(s).replace(/\D/g, '');
    if (d.length === 13 && d.indexOf('977') === 0) d = d.slice(3);
    return /^9[678]\d{8}$/.test(d) ? d : null;
  }
  function parseList(raw) {
    var seen = {}, valid = [], invalid = [], dupes = 0;
    raw.split(/[,;\n\r\t]+/).forEach(function (t) {
      t = t.trim(); if (!t) return;
      var n = normalise(t);
      if (!n) invalid.push(t);
      else if (seen[n]) dupes++;
      else { seen[n] = 1; valid.push(n); }
    });
    return { valid: valid, invalid: invalid, dupes: dupes };
  }
  function parts(text) {
    var unicode = /[^\x00-\x7F]/.test(text), len = text.length;
    if (!len) return { n: 0, unicode: unicode, per: unicode ? 70 : 160 };
    if (unicode) return { n: len <= 70 ? 1 : Math.ceil(len / 67), unicode: true, per: len <= 70 ? 70 : 67 };
    return { n: len <= 160 ? 1 : Math.ceil(len / 153), unicode: false, per: len <= 160 ? 160 : 153 };
  }
  function audience() { var r = form.querySelector('input[name=audience]:checked'); return r ? r.value : 'list'; }

  function recipients() {
    if (mode === 'single') return normalise($('to').value) ? 1 : 0;
    if (audience() === 'users') return users;
    return parseList($('numbers').value).valid.length;
  }

  function update() {
    var msg = $('message').value, p = parts(msg);
    $('m-chars').textContent = msg.length;
    $('m-parts').textContent = p.n;
    $('m-enc').textContent = p.unicode ? 'Unicode (Nepali / emoji)' : 'Plain text';
    var cap = p.n ? p.n * p.per : p.per, left = cap - msg.length;
    $('m-left').textContent = msg.length ? left + ' left in this SMS' : '';
    $('m-bar').style.width = Math.min(100, msg.length / maxChars * 100) + '%';
    $('m-bar').className = 'bar-fill' + (p.n > 2 ? ' warn' : '');
    $('preview').textContent = msg || 'Your message will appear here.';
    $('preview').classList.toggle('empty', !msg);

    if (mode === 'bulk' && audience() === 'list') {
      var l = parseList($('numbers').value);
      $('n-valid').textContent = fmt(l.valid.length);
      $('n-invalid').textContent = fmt(l.invalid.length);
      $('n-dupe').textContent = fmt(l.dupes);
      $('invalid-list').textContent = l.invalid.length ? 'Not valid: ' + l.invalid.slice(0, 6).join(', ') + (l.invalid.length > 6 ? ' …' : '') : '';
    }
    $('list-pane').hidden = audience() !== 'list';

    var to = $('to').value.trim();
    $('to-hint').textContent = !to ? 'Any Nepali mobile: NTC, Ncell or Smart.' : normalise(to) ? '✓ Valid number' : 'Enter 10 digits starting with 96, 97 or 98.';
    $('to-hint').className = 'small hint' + (to && !normalise(to) ? ' sms-err' : to ? ' good' : '');

    var rec = recipients(), cost = rec * p.n;
    $('s-rec').textContent = fmt(rec);
    $('s-parts').textContent = p.n;
    $('s-cost').textContent = fmt(cost);
    $('s-after').textContent = credits == null ? '—' : fmt(credits - cost);
    $('s-after').classList.toggle('neg', credits != null && credits - cost < 0);

    var warn = '';
    if (credits != null && cost > credits) warn = 'Not enough credits for this send.';
    else if (rec > maxRec) warn = 'At most ' + fmt(maxRec) + ' numbers per send.';
    else if (mode === 'bulk' && audience() === 'list' && parseList($('numbers').value).invalid.length) warn = 'Remove the invalid numbers first.';
    $('s-warn').textContent = warn;

    var ok = rec > 0 && msg.trim().length > 0 && msg.length <= maxChars && !warn;
    $('send').disabled = !ok || $('send').hasAttribute('data-off');
    $('send').textContent = rec > 1 ? 'Send to ' + fmt(rec) + ' people' : 'Send SMS';
    form.setAttribute('data-confirm', rec === 1
      ? 'Send this SMS to ' + (mode === 'single' ? '+977 ' + normalise(to) : '1 number') + '? It uses ' + cost + ' credit' + (cost === 1 ? '' : 's') + '.'
      : 'Send this SMS to ' + fmt(rec) + ' people? It uses about ' + fmt(cost) + ' credits and cannot be recalled.');
  }

  if ($('send').disabled) $('send').setAttribute('data-off', '');

  form.querySelectorAll('.seg button').forEach(function (b) {
    b.addEventListener('click', function () {
      mode = b.dataset.mode;
      $('mode').value = mode;
      form.querySelectorAll('.seg button').forEach(function (x) { x.classList.toggle('on', x === b); });
      form.querySelectorAll('[data-pane]').forEach(function (p) { p.hidden = p.dataset.pane !== mode; });
      update();
    });
  });
  form.addEventListener('input', update);
  form.addEventListener('change', update);

  $('template').addEventListener('change', function (e) {
    if (e.target.value) { $('message').value = e.target.value; e.target.value = ''; update(); $('message').focus(); }
  });
  $('clean').addEventListener('click', function () {
    $('numbers').value = parseList($('numbers').value).valid.join('\n');
    update();
  });
  $('csv').addEventListener('change', function (e) {
    var f = e.target.files[0]; if (!f) return;
    var r = new FileReader();
    r.onload = function () {
      // Pull every phone-looking token out of the file, whatever the columns are.
      var found = String(r.result).match(/(\+?977[\s-]?)?9[678][\d\s-]{8,10}/g) || [];
      var cur = $('numbers').value.trim();
      $('numbers').value = (cur ? cur + '\n' : '') + found.map(function (s) { return s.replace(/[\s-]/g, ''); }).join('\n');
      e.target.value = '';
      update();
    };
    r.readAsText(f);
  });
  form.addEventListener('submit', function (e) {
    if ($('send').disabled) { e.preventDefault(); e.stopImmediatePropagation(); form.removeAttribute('data-confirm'); return; }
    // After the confirm dialog (admin.js): lock the button so a double click can't send twice.
    setTimeout(function () {
      if (!e.defaultPrevented) { $('send').disabled = true; $('send').setAttribute('data-off', ''); $('send').textContent = 'Sending…'; }
    }, 0);
  });
  update();
})();
