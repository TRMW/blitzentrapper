// Live preview on /admin/design: the page is shown in an iframe and the
// form's unsaved settings are applied to it as they change, the same way the
// server would render them (SiteDesign, SiteDesignHelper, the layout and
// home/index). Saving still goes through the form.
(function() {
  'use strict';

  var COLOR_FIELDS = ['accent_color', 'accent_text_color', 'background_color', 'header_color',
    'header_text_color', 'panel_color', 'text_color', 'link_color', 'button_color', 'button_text_color',
    'content_link_color', 'nav_hover_color'];
  var FONT_FIELDS = ['heading_font', 'body_font', 'nav_font'];
  var ALLOWED_TAGS = ['A', 'STRONG', 'EM', 'B', 'I', 'BR', 'P', 'U', 'SPAN'];

  function dasherize(field) {
    return field.replace(/_/g, '-');
  }

  function cssUrl(url) {
    return 'url("' + String(url).replace(/["\\\n]/g, '') + '")';
  }

  function safeUrl(url) {
    return /^(https?:\/\/|\/)/i.test(url) ? url : null;
  }

  // SiteDesign#home_video_id
  function youtubeId(url) {
    var match = /(?:youtube\.com\/(?:watch\?(?:.*&)?v=|embed\/|shorts\/)|youtu\.be\/)([\w-]{11})/.exec(url);
    return match && match[1];
  }

  // SiteDesign#feature_embed_src
  function spotifyEmbed(url) {
    var match = /open\.spotify\.com\/(?:embed\/)?(track|album|playlist|artist|episode)\/(\w+)/.exec(url);
    return match && 'https://open.spotify.com/embed/' + match[1] + '/' + match[2];
  }

  // Rails' simple_format with its default sanitizing, closely enough for a
  // preview: blank lines make paragraphs, single newlines <br>, and only a
  // few tags (and safe links) are kept.
  function formatText(doc, text) {
    var fragment = doc.createDocumentFragment();
    String(text).replace(/\r\n?/g, '\n').split(/\n\s*\n/).forEach(function(paragraph) {
      if (!paragraph.trim()) { return; }
      var p = doc.createElement('p');
      var parsed = new DOMParser().parseFromString(paragraph.replace(/\n/g, '<br>'), 'text/html');
      Array.prototype.forEach.call(parsed.body.childNodes, function(node) {
        var clean = cleanNode(doc, node);
        if (clean) { p.appendChild(clean); }
      });
      fragment.appendChild(p);
    });
    return fragment;
  }

  function cleanNode(doc, node) {
    if (node.nodeType === 3) { return doc.createTextNode(node.textContent); }
    if (node.nodeType !== 1 || node.tagName === 'SCRIPT' || node.tagName === 'STYLE') { return null; }
    var children = Array.prototype.map.call(node.childNodes, function(child) { return cleanNode(doc, child); });
    var el;
    if (ALLOWED_TAGS.indexOf(node.tagName) === -1) {
      el = doc.createDocumentFragment();
    } else {
      el = doc.createElement(node.tagName);
      if (node.tagName === 'A' && safeUrl(node.getAttribute('href') || '')) {
        el.setAttribute('href', node.getAttribute('href'));
      }
    }
    children.forEach(function(child) { if (child) { el.appendChild(child); } });
    return el;
  }

  function setHidden(el, hidden) {
    if (!el) { return; }
    if (hidden) { el.setAttribute('hidden', ''); } else { el.removeAttribute('hidden'); }
  }

  function setHref(el, url) {
    if (!el) { return; }
    if (url && safeUrl(url)) { el.setAttribute('href', url); } else { el.removeAttribute('href'); }
  }

  function setSrc(el, src) {
    if (el && el.getAttribute('src') !== src) {
      if (src) { el.setAttribute('src', src); } else { el.removeAttribute('src'); }
    }
  }

  function init(form) {
    var config = JSON.parse(form.dataset.designPreviewConfig);
    var root = document.querySelector('[data-design-preview]');
    var viewport = root.querySelector('[data-design-preview-viewport]');
    var frame = root.querySelector('[data-design-preview-frame]');
    var pageSelect = root.querySelector('[data-design-preview-page]');
    var deviceWidth = 1280;
    var uploads = {};

    function value(field) {
      var input = form.elements['site_design[' + field + ']'];
      return input ? input.value : '';
    }

    function imageUrl(name) {
      if (uploads[name]) { return uploads[name]; }
      var remove = form.querySelector('[data-design-remove-image="' + name + '"]');
      var image = config.images[name];
      return remove && remove.checked ? image.default : image.current;
    }

    function fontsUrl() {
      var families = [];
      FONT_FIELDS.forEach(function(field) {
        var font = config.fonts[value(field)];
        if (font && font.google && families.indexOf(font.google) === -1) { families.push(font.google); }
      });
      if (!families.length) { return null; }
      return config.fontsUrl + '?' + families.map(function(f) { return 'family=' + f; }).join('&') + '&display=swap';
    }

    function apply() {
      var doc;
      try { doc = frame.contentDocument; } catch { return; }
      if (!doc || !doc.documentElement || !doc.body) { return; }
      var style = doc.documentElement.style;

      COLOR_FIELDS.forEach(function(field) {
        style.setProperty('--' + dasherize(field), value(field));
      });
      Object.keys(config.choices).forEach(function(field) {
        var vars = config.choices[field][value(field)] || {};
        Object.keys(vars).forEach(function(name) { style.setProperty('--' + name, vars[name]); });
      });
      FONT_FIELDS.forEach(function(field) {
        var font = config.fonts[value(field)];
        if (font) { style.setProperty('--' + dasherize(field), font.stack); }
      });
      var url = fontsUrl();
      var link = doc.getElementById('design-preview-fonts');
      if (url) {
        if (!link) {
          link = doc.createElement('link');
          link.id = 'design-preview-fonts';
          link.rel = 'stylesheet';
          doc.head.appendChild(link);
        }
        if (link.getAttribute('href') !== url) { link.setAttribute('href', url); }
      }

      // Images
      style.setProperty('--background-image', cssUrl(imageUrl('background_image')));
      doc.querySelectorAll('.header__logo, .homepage__logo').forEach(function(img) { setSrc(img, imageUrl('logo')); });
      doc.querySelectorAll('.homepage__feature-image').forEach(function(img) { setSrc(img, imageUrl('feature_image')); });
      var hero = doc.querySelector('.homepage__hero');
      if (hero) { hero.style.setProperty('--home-image', cssUrl(imageUrl('home_image'))); }
      var feature = doc.querySelector('.homepage__feature');
      if (feature) { feature.style.setProperty('--feature-background', cssUrl(imageUrl('feature_background_image'))); }

      // Header: nav buttons and social icons (SiteDesign#nav_link_list)
      var nav = doc.querySelector('.site-nav__links');
      if (nav) {
        nav.textContent = '';
        value('nav_links').split('\n').forEach(function(line) {
          var parts = line.split('|');
          var label = parts.shift().trim();
          var href = parts.join('|').trim();
          if (!label || !safeUrl(href)) { return; }
          var a = doc.createElement('a');
          a.className = 'site-nav__link';
          a.textContent = label;
          a.setAttribute('href', href);
          nav.appendChild(a);
        });
      }
      ['instagram', 'facebook'].forEach(function(name) {
        var icon = doc.querySelector('[data-social="' + name + '"]');
        var href = value(name + '_url').trim();
        setHidden(icon, !href);
        setHref(icon, href);
      });

      // /home text
      var headline = doc.querySelector('.homepage__headline');
      if (headline) {
        headline.textContent = value('home_headline');
        setHidden(headline, !value('home_headline').trim());
        setHref(headline, value('home_headline_url').trim());
      }
      var body = doc.querySelector('.homepage__body');
      if (body) { body.replaceChildren(formatText(doc, value('home_body'))); }
      var video = doc.querySelector('.homepage__video');
      if (video) {
        var id = youtubeId(value('home_video_url'));
        setHidden(video, !id);
        setSrc(video.querySelector('iframe'), id && 'https://www.youtube-nocookie.com/embed/' + id);
      }
      var heading = doc.querySelector('.homepage__feature-heading');
      if (heading) {
        heading.textContent = value('feature_heading');
        setHidden(heading, !value('feature_heading').trim());
      }
      var embed = doc.querySelector('.homepage__embed');
      if (embed) {
        var src = spotifyEmbed(value('feature_embed_url'));
        setHidden(embed, !src);
        setSrc(embed, src);
      }
      var featureBody = doc.querySelector('.homepage__feature-body');
      if (featureBody) { featureBody.replaceChildren(formatText(doc, value('feature_body'))); }
      setHref(doc.querySelector('.homepage__feature-link'), value('feature_url').trim());

      // Custom CSS goes last, like the layout's site-design-custom tag.
      var custom = doc.getElementById('site-design-custom');
      if (!custom) {
        custom = doc.createElement('style');
        custom.id = 'site-design-custom';
        doc.head.appendChild(custom);
      }
      custom.textContent = value('custom_css');
    }

    // The iframe is laid out at a real device width and scaled to fit.
    function resize() {
      var available = viewport.clientWidth;
      var scale = Math.min(1, available / deviceWidth);
      frame.style.width = deviceWidth + 'px';
      frame.style.height = (viewport.clientHeight / scale) + 'px';
      frame.style.transform = 'scale(' + scale + ')';
      frame.style.left = Math.max(0, (available - deviceWidth * scale) / 2) + 'px';
    }

    var pending = null;
    function schedule() {
      if (pending) { return; }
      pending = window.requestAnimationFrame(function() {
        pending = null;
        apply();
      });
    }

    form.addEventListener('input', schedule);
    form.addEventListener('change', function(event) {
      var input = event.target;
      var name = input.dataset.designImage;
      if (name) {
        if (uploads[name]) { URL.revokeObjectURL(uploads[name]); }
        uploads[name] = input.files && input.files[0] ? URL.createObjectURL(input.files[0]) : null;
      }
      schedule();
    });
    // Apply on load, and also as soon as a new page's DOM is ready (after a
    // click inside the preview or a page change), so the saved design doesn't
    // flash while the page's images load.
    frame.addEventListener('load', function() {
      apply();
      try { frame.contentWindow.addEventListener('beforeunload', watchNextPage); } catch { /* not our page */ }
    });
    function watchNextPage() {
      var oldDoc = frame.contentDocument;
      var tries = 0;
      var timer = window.setInterval(function() {
        tries += 1;
        var doc = null;
        try { doc = frame.contentDocument; } catch { /* not our page */ }
        if ((doc && doc !== oldDoc && doc.readyState !== 'loading') || tries > 200) {
          window.clearInterval(timer);
          apply();
        }
      }, 25);
    }

    pageSelect.addEventListener('change', function() {
      frame.setAttribute('src', pageSelect.value);
    });
    root.querySelectorAll('[data-design-preview-width]').forEach(function(button) {
      button.addEventListener('click', function() {
        deviceWidth = parseInt(button.dataset.designPreviewWidth, 10);
        root.querySelectorAll('[data-design-preview-width]').forEach(function(b) {
          b.classList.toggle('is-active', b === button);
        });
        resize();
      });
    });
    window.addEventListener('resize', resize);
    resize();
    apply();
  }

  document.addEventListener('DOMContentLoaded', function() {
    var form = document.querySelector('form[data-design-preview-config]');
    if (form && document.querySelector('[data-design-preview]')) { init(form); }
  });
})();
