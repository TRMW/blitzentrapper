// The Contact page's tile list on /admin/design: add, remove and reorder
// tiles, and show the fields for each tile's kind. Changes fire an "input"
// event on the form so the live preview (site_design_preview.js) updates.
(function() {
  'use strict';

  function tiles(list) {
    return Array.prototype.filter.call(list.querySelectorAll('[data-contact-tile]'), function(tile) {
      return !tile.hidden;
    });
  }

  function renumber(list) {
    tiles(list).forEach(function(tile, index) {
      tile.querySelector('[data-contact-tile-position]').value = index;
      tile.querySelector('[data-contact-tile-label]').textContent = 'Tile ' + (index + 1);
    });
  }

  function showKind(tile) {
    var kind = tile.querySelector('[data-contact-tile-kind]').value;
    tile.querySelectorAll('[data-contact-tile-for]').forEach(function(section) {
      section.hidden = section.dataset.contactTileFor !== kind;
    });
  }

  function changed(form) {
    form.dispatchEvent(new Event('input', { bubbles: true }));
  }

  function init(fieldset) {
    var form = fieldset.closest('form');
    var list = fieldset.querySelector('[data-contact-tiles]');
    var template = fieldset.querySelector('[data-contact-tile-template]');

    fieldset.querySelectorAll('[data-contact-tile-add]').forEach(function(button) {
      button.addEventListener('click', function() {
        var html = template.innerHTML.replace(/NEW_TILE/g, String(Date.now()));
        list.insertAdjacentHTML('beforeend', html);
        var tile = list.lastElementChild;
        tile.querySelector('[data-contact-tile-kind]').value = button.dataset.contactTileAdd;
        showKind(tile);
        renumber(list);
        changed(form);
        tile.scrollIntoView({ block: 'nearest' });
      });
    });

    list.addEventListener('click', function(event) {
      var tile = event.target.closest('[data-contact-tile]');
      if (!tile) { return; }
      if (event.target.closest('[data-contact-tile-remove]')) {
        var id = tile.querySelector('[data-contact-tile-id]');
        if (id) {
          tile.querySelector('[data-contact-tile-destroy]').value = '1';
          tile.hidden = true;
        } else {
          tile.remove();
        }
      } else if (event.target.closest('[data-contact-tile-move]')) {
        var visible = tiles(list);
        var index = visible.indexOf(tile) + parseInt(event.target.closest('[data-contact-tile-move]').dataset.contactTileMove, 10);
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
      var tile = event.target.closest('[data-contact-tile]');
      if (tile && event.target.matches('[data-contact-tile-kind]')) { showKind(tile); }
    });

    renumber(list);
  }

  document.addEventListener('DOMContentLoaded', function() {
    document.querySelectorAll('[data-contact-tiles]').forEach(function(list) {
      init(list.closest('fieldset'));
    });
  });
})();
