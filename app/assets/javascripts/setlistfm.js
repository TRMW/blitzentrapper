// Loads the setlist.fm setlist into show pages that have no setlist of
// their own (see ShowsController#setlistfm). It's fetched after the page
// loads so the show page never waits on setlist.fm, and so crawlers that
// don't run scripts don't use up the API quota.
document.addEventListener('DOMContentLoaded', function() {
  var el = document.querySelector('[data-setlistfm-url]');
  if (!el) { return; }

  fetch(el.getAttribute('data-setlistfm-url'), { headers: { 'Accept': 'text/html', 'X-Requested-With': 'XMLHttpRequest' } })
    .then(function(response) { return response.status === 200 ? response.text() : ''; })
    .then(function(html) { el.innerHTML = html; })
    .catch(function() {});
});
