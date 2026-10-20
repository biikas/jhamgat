// Jhamgat admin: tiny progressive enhancements (no inline scripts; the CSP only allows this file).
document.addEventListener('submit', function (e) {
  var msg = e.target.getAttribute('data-confirm');
  if (msg && !window.confirm(msg)) e.preventDefault();
});
document.addEventListener('change', function (e) {
  if (e.target.matches('[data-autosubmit]')) e.target.form.submit();
});
document.addEventListener('click', function (e) {
  var b = e.target.closest('[data-copy]');
  if (!b) return;
  navigator.clipboard && navigator.clipboard.writeText(b.getAttribute('data-copy'));
  b.textContent = 'Copied';
});
