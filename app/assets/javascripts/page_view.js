// Confirms a person's page view (see ApplicationController#add_page_view_beacon
// and PageViewsController). This must stay in an external script: scrapers
// that run inline JavaScript but don't load the page's scripts never send it.
document.addEventListener('DOMContentLoaded', function() {
  var el = document.getElementById('page-view');
  if (!el) { return; }

  var data = new FormData();
  data.append('token', el.getAttribute('data-token'));
  var url = el.getAttribute('data-url');
  if (!(navigator.sendBeacon && navigator.sendBeacon(url, data))) {
    fetch(url, { method: 'POST', body: data, keepalive: true, credentials: 'same-origin' });
  }
});
