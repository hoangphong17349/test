(function () {
  'use strict';

  var D = window.FIFA_DATA;

  // Tên giải đấu: [tên gốc, giải thích tiếng Việt]
  var COMP = {
    'Italy Cup': ['Italy Cup', 'cúp quốc gia Ý'],
    'Serie A': ['Serie A', 'giải vô địch quốc gia Ý'],
    'Supercoppa Italiana': ['Supercoppa Italiana', 'Siêu cúp Ý'],
    'UEFA-Cup (- 2009)': ['UEFA Cup', 'cúp châu Âu của UEFA, giải thứ hai châu Âu, nay là Europa League'],
    'UEFA Cup Winners\' Cup (-1999)': ['UEFA Cup Winners\' Cup', 'cúp các nhà vô địch cúp quốc gia châu Âu, đã ngừng tổ chức sau 1999'],
    'UEFA Intertoto Cup (-2009)': ['UEFA Intertoto Cup', 'giải phụ mùa hè của UEFA, đã ngừng tổ chức'],
    'UEFA Champions League': ['UEFA Champions League', 'giải đấu cấp câu lạc bộ danh giá nhất châu Âu'],
    'UEFA Champions League Qualifying': ['UEFA Champions League Qualifying', 'vòng loại Champions League'],
    'UEFA Super Cup': ['UEFA Super Cup', 'Siêu cúp châu Âu, trận giữa hai nhà vô địch hai giải châu Âu'],
    'Intercontinental Cup': ['Intercontinental Cup', 'cúp liên lục địa, nhà vô địch châu Âu gặp nhà vô địch Nam Mỹ'],
    'FIFA Club World Cup': ['FIFA Club World Cup', 'giải vô địch các câu lạc bộ thế giới'],
    'Copa del Rey': ['Copa del Rey', 'cúp quốc gia Tây Ban Nha'],
    'LaLiga': ['LaLiga', 'giải vô địch quốc gia Tây Ban Nha'],
    'Supercopa': ['Supercopa', 'Siêu cúp Tây Ban Nha'],
    'Ligue 1': ['Ligue 1', 'giải vô địch quốc gia Pháp'],
    'Coupe de France': ['Coupe de France', 'cúp quốc gia Pháp'],
    'Coupe de la Ligue': ['Coupe de la Ligue', 'cúp liên đoàn Pháp'],
    'Trophée des Champions': ['Trophée des Champions', 'Siêu cúp Pháp'],
    'Eredivisie': ['Eredivisie', 'giải vô địch quốc gia Hà Lan'],
    'KNVB Beker': ['KNVB Beker', 'cúp quốc gia Hà Lan'],
    'Premier League': ['Premier League', 'giải Ngoại hạng Anh'],
    'FA Cup': ['FA Cup', 'cúp quốc gia Anh'],
    'Community Shield': ['Community Shield', 'Siêu cúp Anh'],
    'Bundesliga': ['Bundesliga', 'giải vô địch quốc gia Đức'],
    'DFB-Pokal': ['DFB-Pokal', 'cúp quốc gia Đức'],
    'Franz-Beckenbauer-Supercup': ['Franz-Beckenbauer-Supercup', 'Siêu cúp Đức'],
    'Major League Soccer': ['Major League Soccer', 'giải nhà nghề Mỹ, viết tắt MLS'],
    'US Open Cup': ['US Open Cup', 'cúp quốc gia Mỹ'],
    'Leagues Cup': ['Leagues Cup', 'giải đấu giữa các câu lạc bộ của Mỹ và Mexico']
  };

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }

  function fmt(n) {
    return Number(n).toLocaleString('vi-VN');
  }

  function scoreText(e) {
    return e.unit === 'percent' ? e.score + ' phiếu bầu' : e.score + ' điểm';
  }

  function metaText(e) {
    var parts = [e.country];
    if (e.club) parts.push(e.club);
    return parts.join(' · ');
  }

  /* ---------- Trang chủ ---------- */
  function renderHome() {
    var app = document.getElementById('app');
    var facts = document.getElementById('facts');

    var wins = {};
    var withResults = 0;
    var latest = null;
    D.years.forEach(function (y) {
      if (!y.entries.length) return;
      withResults++;
      latest = y.year;
      var n = y.entries[0].name;
      wins[n] = (wins[n] || 0) + 1;
    });
    var max = 0;
    Object.keys(wins).forEach(function (k) { if (wins[k] > max) max = wins[k]; });
    var best = Object.keys(wins).filter(function (k) { return wins[k] === max; });

    [
      [String(withResults), 'kỳ trao giải có kết quả'],
      [max + ' lần', 'nhiều nhất: ' + best.join(', ')],
      [String(latest), 'năm mới nhất có kết quả']
    ].forEach(function (f) {
      var box = el('div', 'fact');
      box.appendChild(el('b', null, f[0]));
      box.appendChild(el('span', null, f[1]));
      facts.appendChild(box);
    });

    var decades = {};
    D.years.forEach(function (y) {
      var d = Math.floor(y.year / 10) * 10;
      (decades[d] = decades[d] || []).push(y);
    });

    Object.keys(decades).sort().forEach(function (d) {
      var list = decades[d];
      var sec = el('section', 'decade');
      var h = el('h2', null, 'Thập niên ' + d);
      h.appendChild(el('small', null, list[0].year + '–' + list[list.length - 1].year));
      sec.appendChild(h);

      var grid = el('div', 'tiles');
      list.forEach(function (y) {
        var a = el('a', 'tile');
        a.href = 'year.html?y=' + y.year;
        a.appendChild(el('span', 'y', String(y.year)));
        if (y.entries.length) {
          a.appendChild(el('span', 'w', y.entries[0].name));
        } else {
          a.classList.add('pending');
          a.appendChild(el('span', 'w', 'Chưa có kết quả'));
        }
        grid.appendChild(a);
      });
      sec.appendChild(grid);
      app.appendChild(sec);
    });
  }

  /* ---------- Trang năm ---------- */
  function statBox(value, label, hint) {
    var b = el('div', 'stat');
    b.appendChild(el('b', null, fmt(value)));
    b.appendChild(el('span', null, label));
    b.appendChild(el('small', null, hint));
    return b;
  }

  function chip(label, value) {
    var c = el('span', 'chip');
    c.appendChild(el('b', null, fmt(value)));
    c.appendChild(document.createTextNode(' ' + label));
    return c;
  }

  function buildStatsPanel(stats) {
    var p = el('div', 'panel');
    p.id = 'stats-panel';

    var s = el('p', 'season');
    s.textContent = 'Mùa giải (season: một mùa bóng, thường kéo dài từ tháng 8 đến tháng 5 năm sau) ' +
      stats.season + ' · Câu lạc bộ: ' + stats.clubs;
    p.appendChild(s);

    p.appendChild(el('h3', null, 'Tổng cộng cả mùa (cộng mọi giải đấu)'));
    var g = el('div', 'statgrid');
    var t = stats.total;
    g.appendChild(statBox(t.apps, 'Số trận', 'appearances: số lần ra sân'));
    g.appendChild(statBox(t.goals, 'Bàn thắng', 'goals: số lần ghi bàn'));
    g.appendChild(statBox(t.assists, 'Kiến tạo', 'assists: đường chuyền dẫn thẳng đến bàn thắng'));
    g.appendChild(statBox(t.yellow, 'Thẻ vàng', 'yellow cards: thẻ cảnh cáo'));
    g.appendChild(statBox(t.red, 'Thẻ đỏ', 'red cards: thẻ truất quyền thi đấu'));
    g.appendChild(statBox(t.minutes, 'Phút thi đấu', 'minutes: tổng số phút có mặt trên sân'));
    p.appendChild(g);

    p.appendChild(el('h3', null, 'Chi tiết từng giải đấu'));
    var cg = el('div', 'comps');
    var multiClub = stats.clubs.indexOf(' và ') !== -1;
    stats.comps.forEach(function (c) {
      var info = COMP[c.name] || [c.name, null];
      var card = el('div', 'comp');
      card.appendChild(el('span', 'cn', info[0]));
      if (info[1]) card.appendChild(el('span', 'cd', '(' + info[1] + ')'));
      if (multiClub) card.appendChild(el('span', 'cl', c.club));
      var chips = el('div', 'chips');
      chips.appendChild(chip('trận', c.apps));
      chips.appendChild(chip('bàn', c.goals));
      chips.appendChild(chip('kiến tạo', c.assists));
      chips.appendChild(chip('thẻ vàng', c.yellow));
      chips.appendChild(chip('thẻ đỏ', c.red));
      chips.appendChild(chip('phút', c.minutes));
      card.appendChild(chips);
      cg.appendChild(card);
    });
    p.appendChild(cg);

    if (stats.source) {
      var src = el('p', 'source');
      src.appendChild(document.createTextNode('Nguồn số liệu: '));
      var a = el('a', null, 'Transfermarkt (trang dữ liệu bóng đá)');
      a.href = stats.source;
      a.target = '_blank';
      a.rel = 'noopener';
      src.appendChild(a);
      p.appendChild(src);
    }
    return p;
  }

  function buildChampion(e, stats) {
    var box = el('section', 'champ');
    var inner = el(stats ? 'button' : 'div', 'champ-btn');
    if (stats) {
      inner.type = 'button';
      inner.setAttribute('aria-expanded', 'true');
      inner.setAttribute('aria-controls', 'stats-panel');
    }

    inner.appendChild(el('span', 'badge', '1'));

    var who = el('span', 'who');
    who.appendChild(el('span', 'name', e.name));
    who.appendChild(el('span', 'meta', metaText(e)));
    if (stats) who.appendChild(el('span', 'hint', 'Top 1 (hạng nhất) · bấm để gập hoặc mở số liệu'));
    inner.appendChild(who);

    var sc = el('span', 'score');
    sc.appendChild(el('b', null, e.score + (e.unit === 'percent' ? '' : '')));
    sc.appendChild(el('span', null, e.unit === 'percent' ? 'phiếu bầu' : 'điểm'));
    inner.appendChild(sc);

    if (stats) inner.appendChild(el('span', 'chev', '▾'));
    box.appendChild(inner);

    if (stats) {
      var panel = buildStatsPanel(stats);
      box.appendChild(panel);
      inner.addEventListener('click', function () {
        var open = inner.getAttribute('aria-expanded') === 'true';
        inner.setAttribute('aria-expanded', open ? 'false' : 'true');
        panel.hidden = open;
      });
    }
    return box;
  }

  function buildRow(e) {
    var li = el('li', 'rank');
    var n = el('span', 'n', String(e.rank));
    if (e.tie) {
      n.textContent = e.rank + '=';
      n.appendChild(el('small', null, 'đồng hạng'));
    }
    li.appendChild(n);

    var who = el('span', 'who');
    who.appendChild(el('span', 'name', e.name));
    who.appendChild(el('span', 'meta', metaText(e)));
    li.appendChild(who);

    var sc = el('span', 'score');
    sc.appendChild(el('b', null, e.score));
    sc.appendChild(el('span', null, e.unit === 'percent' ? 'phiếu bầu' : 'điểm'));
    li.appendChild(sc);
    return li;
  }

  function renderYear() {
    var app = document.getElementById('app');
    var pager = document.getElementById('pager');
    var wanted = parseInt(new URLSearchParams(location.search).get('y'), 10);
    var idx = -1;
    D.years.forEach(function (y, i) { if (y.year === wanted) idx = i; });

    if (idx === -1) {
      document.title = 'Không tìm thấy năm này';
      var miss = el('div', 'empty');
      miss.appendChild(document.createTextNode('Không có dữ liệu cho năm này. '));
      var back = el('a', null, 'Về trang chủ');
      back.href = 'index.html';
      miss.appendChild(back);
      app.appendChild(miss);
      return;
    }

    var y = D.years[idx];
    document.title = y.year + ' · Cầu thủ nam xuất sắc nhất năm của FIFA';

    // Chuyển năm trước / sau
    function pageLink(target, label) {
      if (!target) return el('span', null, label);
      var a = el('a', null, label);
      a.href = 'year.html?y=' + target.year;
      return a;
    }
    pager.appendChild(pageLink(D.years[idx - 1], idx > 0 ? '← ' + D.years[idx - 1].year : '←'));
    pager.appendChild(pageLink(D.years[idx + 1], idx < D.years.length - 1 ? D.years[idx + 1].year + ' →' : '→'));

    var head = el('header', 'yhead');
    head.appendChild(el('p', 'eyebrow', 'FIFA (Liên đoàn bóng đá thế giới)'));
    head.appendChild(el('h1', null, String(y.year)));
    head.appendChild(el('p', null, y.award));
    app.appendChild(head);

    if (!y.entries.length) {
      app.appendChild(el('div', 'empty', y.pending || 'Chưa có kết quả.'));
      return;
    }

    app.appendChild(buildChampion(y.entries[0], y.stats));

    if (y.entries.length > 1) {
      var last = y.entries.length;
      app.appendChild(el('h2', 'section-title', 'Từ hạng 2 đến hạng ' + y.entries[last - 1].rank));
      var ul = el('ul', 'ranks');
      y.entries.slice(1).forEach(function (e) { ul.appendChild(buildRow(e)); });
      app.appendChild(ul);
    }

    if (y.notes && y.notes.length) {
      var note = el('div', 'note');
      y.notes.forEach(function (t) { note.appendChild(el('p', null, t)); });
      app.appendChild(note);
    }
  }

  var page = document.body.getAttribute('data-page') || (document.getElementById('facts') ? 'home' : 'year');
  if (page === 'home') renderHome();
  else if (page === 'year') renderYear();
})();
