(function () {
  'use strict';

  var D = window.FIFA_DATA;

  // Competition names: [original name, plain-English explanation]
  var COMP = {
    'Italy Cup': ['Italy Cup', 'the Italian national knockout cup'],
    'Serie A': ['Serie A', "Italy's top league"],
    'Supercoppa Italiana': ['Supercoppa Italiana', 'the Italian Super Cup'],
    'UEFA-Cup (- 2009)': ['UEFA Cup', "Europe's second-tier club competition, now called the Europa League"],
    'UEFA Cup Winners\' Cup (-1999)': ['UEFA Cup Winners\' Cup', 'a European cup for domestic cup winners, discontinued after 1999'],
    'UEFA Intertoto Cup (-2009)': ['UEFA Intertoto Cup', 'a summer UEFA tournament, now discontinued'],
    'UEFA Champions League': ['UEFA Champions League', "Europe's top club competition"],
    'UEFA Champions League Qualifying': ['UEFA Champions League Qualifying', 'the qualifying rounds before the Champions League'],
    'UEFA Super Cup': ['UEFA Super Cup', "a single match between the winners of Europe's two main club competitions"],
    'Intercontinental Cup': ['Intercontinental Cup', 'a match between the European and South American club champions'],
    'FIFA Club World Cup': ['FIFA Club World Cup', 'the world championship for club teams'],
    'Copa del Rey': ['Copa del Rey', 'the Spanish national knockout cup'],
    'LaLiga': ['LaLiga', "Spain's top league"],
    'Supercopa': ['Supercopa', 'the Spanish Super Cup'],
    'Ligue 1': ['Ligue 1', "France's top league"],
    'Coupe de France': ['Coupe de France', 'the French national knockout cup'],
    'Coupe de la Ligue': ['Coupe de la Ligue', 'the French League Cup'],
    'Trophée des Champions': ['Trophée des Champions', 'the French Super Cup'],
    'Eredivisie': ['Eredivisie', "the Netherlands' top league"],
    'KNVB Beker': ['KNVB Beker', 'the Dutch national knockout cup'],
    'Premier League': ['Premier League', "England's top league"],
    'FA Cup': ['FA Cup', 'the English national knockout cup'],
    'Community Shield': ['Community Shield', 'the English Super Cup'],
    'Bundesliga': ['Bundesliga', "Germany's top league"],
    'DFB-Pokal': ['DFB-Pokal', 'the German national knockout cup'],
    'Franz-Beckenbauer-Supercup': ['Franz-Beckenbauer-Supercup', 'the German Super Cup'],
    'Major League Soccer': ['Major League Soccer', "the top league in the USA, abbreviated MLS"],
    'US Open Cup': ['US Open Cup', 'the American national knockout cup'],
    'Leagues Cup': ['Leagues Cup', 'a tournament between American and Mexican clubs']
  };

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }

  function fmt(n) {
    return Number(n).toLocaleString('en-US');
  }

  function unitText(e) {
    return e.unit === 'percent' ? 'of the vote' : 'points';
  }

  function metaText(e) {
    var parts = [e.country];
    if (e.club) parts.push(e.club);
    return parts.join(' · ');
  }

  /* ---------- Home page ---------- */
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
      [String(withResults), 'years with results'],
      [max + ' wins', 'most wins: ' + best.join(', ')],
      [String(latest), 'latest year with results']
    ].forEach(function (f) {
      var box = el('div', 'fact');
      box.appendChild(el('b', null, f[0]));
      box.appendChild(el('span', null, f[1]));
      facts.appendChild(box);
    });

    // One plain grid, in year order
    var grid = el('div', 'tiles');
    D.years.forEach(function (y) {
      var a = el('a', 'tile');
      a.href = 'year.html?y=' + y.year;
      a.appendChild(el('span', 'y', String(y.year)));
      if (y.entries.length) {
        a.appendChild(el('span', 'w', y.entries[0].name));
      } else {
        a.classList.add('pending');
        a.appendChild(el('span', 'w', 'No result yet'));
      }
      grid.appendChild(a);
    });
    app.appendChild(grid);
  }

  /* ---------- Year page ---------- */
  function statBox(value, label, hint) {
    var b = el('div', 'stat');
    b.appendChild(el('b', null, fmt(value)));
    b.appendChild(el('span', null, label));
    b.appendChild(el('small', null, '(' + hint + ')'));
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

    var multiClub = stats.clubs.indexOf(' and ') !== -1;
    var s = el('p', 'season');
    s.textContent = 'Season (a football year, running from about August to May): ' + stats.season +
      ' · ' + (multiClub ? 'Clubs: ' : 'Club: ') + stats.clubs;
    p.appendChild(s);

    p.appendChild(el('h3', null, 'Season total (all competitions added together)'));
    var g = el('div', 'statgrid');
    var t = stats.total;
    g.appendChild(statBox(t.apps, 'Appearances', 'matches played'));
    g.appendChild(statBox(t.goals, 'Goals', 'times he scored'));
    g.appendChild(statBox(t.assists, 'Assists', 'passes that directly set up a goal'));
    g.appendChild(statBox(t.yellow, 'Yellow cards', 'official warnings'));
    g.appendChild(statBox(t.red, 'Red cards', 'sent off the pitch'));
    g.appendChild(statBox(t.minutes, 'Minutes', 'time spent on the pitch'));
    p.appendChild(g);

    p.appendChild(el('h3', null, 'Breakdown by competition'));
    var cg = el('div', 'comps');
    stats.comps.forEach(function (c) {
      var info = COMP[c.name] || [c.name, null];
      var card = el('div', 'comp');
      card.appendChild(el('span', 'cn', info[0]));
      if (info[1]) card.appendChild(el('span', 'cd', '(' + info[1] + ')'));
      if (multiClub) card.appendChild(el('span', 'cl', c.club));
      var chips = el('div', 'chips');
      chips.appendChild(chip('matches', c.apps));
      chips.appendChild(chip('goals', c.goals));
      chips.appendChild(chip('assists', c.assists));
      chips.appendChild(chip('yellow', c.yellow));
      chips.appendChild(chip('red', c.red));
      chips.appendChild(chip('min', c.minutes));
      card.appendChild(chips);
      cg.appendChild(card);
    });
    p.appendChild(cg);

    if (stats.source) {
      var src = el('p', 'source');
      src.appendChild(document.createTextNode('Stats source: '));
      var a = el('a', null, 'Transfermarkt (a football data website)');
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
    if (stats) who.appendChild(el('span', 'hint', 'Rank 1 (the winner) · click to collapse or expand the stats'));
    inner.appendChild(who);

    var sc = el('span', 'score');
    sc.appendChild(el('b', null, e.score));
    sc.appendChild(el('span', null, unitText(e)));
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
      n.appendChild(el('small', null, 'tied'));
    }
    li.appendChild(n);

    var who = el('span', 'who');
    who.appendChild(el('span', 'name', e.name));
    who.appendChild(el('span', 'meta', metaText(e)));
    li.appendChild(who);

    var sc = el('span', 'score');
    sc.appendChild(el('b', null, e.score));
    sc.appendChild(el('span', null, unitText(e)));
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
      document.title = 'Year not found';
      var miss = el('div', 'empty');
      miss.appendChild(document.createTextNode('There is no data for this year. '));
      var back = el('a', null, 'Back to the home page');
      back.href = 'index.html';
      miss.appendChild(back);
      app.appendChild(miss);
      return;
    }

    var y = D.years[idx];
    document.title = y.year + " · FIFA Men's Player of the Year";

    // Previous / next year
    function pageLink(target, label) {
      if (!target) return el('span', null, label);
      var a = el('a', null, label);
      a.href = 'year.html?y=' + target.year;
      return a;
    }
    pager.appendChild(pageLink(D.years[idx - 1], idx > 0 ? '← ' + D.years[idx - 1].year : '←'));
    pager.appendChild(pageLink(D.years[idx + 1], idx < D.years.length - 1 ? D.years[idx + 1].year + ' →' : '→'));

    var head = el('header', 'yhead');
    head.appendChild(el('p', 'eyebrow', 'FIFA (the international governing body of football)'));
    head.appendChild(el('h1', null, String(y.year)));
    head.appendChild(el('p', null, y.award));
    app.appendChild(head);

    if (!y.entries.length) {
      app.appendChild(el('div', 'empty', y.pending || 'No result yet.'));
      return;
    }

    app.appendChild(buildChampion(y.entries[0], y.stats));

    if (y.entries.length > 1) {
      var last = y.entries.length;
      app.appendChild(el('h2', 'section-title', 'Ranks 2 to ' + y.entries[last - 1].rank));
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
