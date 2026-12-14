// The About page's tile list on /admin/design: add, remove and reorder
// tiles, and show the fields for each tile's kind. Changes fire an "input"
// event on the form so the live preview (site_design_preview.js) updates.
(function() {
  'use strict';

  function tiles(list) {
    return Array.prototype.filter.call(list.querySelectorAll('[data-about-tile]'), function(tile) {
      return !tile.hidden;
    });
  }

  function renumber(list) {
    tiles(list).forEach(function(tile, index) {
      tile.querySelector('[data-about-tile-position]').value = index;
      tile.querySelector('[data-about-tile-label]').textContent = 'Tile ' + (index + 1);
    });
  }

  function showKind(tile) {
    var kind = tile.querySelector('[data-about-tile-kind]').value;
    tile.querySelectorAll('[data-about-tile-for]').forEach(function(section) {
      section.hidden = section.dataset.aboutTileFor !== kind;
    });
  }

  function changed(form) {
    form.dispatchEvent(new Event('input', { bubbles: true }));
  }

  function init(fieldset) {
    var form = fieldset.closest('form');
    var list = fieldset.querySelector('[data-about-tiles]');
    var template = fieldset.querySelector('[data-about-tile-template]');

    fieldset.querySelectorAll('[data-about-tile-add]').forEach(function(button) {
      button.addEventListener('click', function() {
        var html = template.innerHTML.replace(/NEW_TILE/g, String(Date.now()));
        list.insertAdjacentHTML('beforeend', html);
        var tile = list.lastElementChild;
        tile.querySelector('[data-about-tile-kind]').value = button.dataset.aboutTileAdd;
        showKind(tile);
        renumber(list);
        changed(form);
        tile.scrollIntoView({ block: 'nearest' });
      });
    });

    list.addEventListener('click', function(event) {
      var tile = event.target.closest('[data-about-tile]');
      if (!tile) { return; }
      if (event.target.closest('[data-about-tile-remove]')) {
        var id = tile.querySelector('[data-about-tile-id]');
        if (id) {
          tile.querySelector('[data-about-tile-destroy]').value = '1';
          tile.hidden = true;
        } else {
          tile.remove();
        }
      } else if (event.target.closest('[data-about-tile-move]')) {
        var visible = tiles(list);
        var index = visible.indexOf(tile) + parseInt(event.target.closest('[data-about-tile-move]').dataset.aboutTileMove, 10);
        if (index < 0 || index >= visible.length) { return; }
        var other = visible[index];
        if (index < visible.indexOf(tile)) { list.insertBefore(tile, other); } else { list.insertBefore(other, tile); }
      } else {
        return;
      }
      renumber(list);
      changed(form);
    });

    list.addEventListener('change', function(event) {
      var tile = event.target.closest('[data-about-tile]');
      if (tile && event.target.matches('[data-about-tile-kind]')) { showKind(tile); }
    });

    renumber(list);
  }

  document.addEventListener('DOMContentLoaded', function() {
    document.querySelectorAll('[data-about-tiles]').forEach(function(list) {
      init(list.closest('fieldset'));
    });
  });
})();
