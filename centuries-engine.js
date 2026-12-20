/*
    «СТОЛЕТИЯ» — ДВИЖОК ИГРЫ

    Здесь только правила, без кнопок и рисования:
    - создание придуманного мира (материки, моря, провинции, страны);
    - экономика, войска, сражения;
    - дипломатия: отношения, союзы, пакты, войны, мир;
    - внутренняя политика: порядок в стране, курс, мятежи;
    - ИИ соперников.
    Рисует и показывает всё это файл centuries.js.

    Мир создаётся из «зерна» (seed): одно и то же зерно всегда даёт
    одну и ту же карту, поэтому в сохранение карта не попадает.
*/

(function () {
    "use strict";

    /* =====================================================
       СЛУЧАЙНЫЕ ЧИСЛА И ШУМ ДЛЯ РЕЛЬЕФА
       ===================================================== */

    // Генератор случайных чисел по зерну (mulberry32)
    function makeRng(seed) {
        let a = seed >>> 0;
        return function () {
            a = (a + 0x6d2b79f5) >>> 0;
            let t = a;
            t = Math.imul(t ^ (t >>> 15), t | 1);
            t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
            return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
        };
    }

    function makeNoise(rng) {
        const size = 256;
        const perm = new Uint8Array(size * 2);
        const vals = new Float32Array(size);
        for (let i = 0; i < size; i++) {
            perm[i] = i;
            vals[i] = rng();
        }
        for (let i = size - 1; i > 0; i--) {
            const j = Math.floor(rng() * (i + 1));
            const t = perm[i];
            perm[i] = perm[j];
            perm[j] = t;
        }
        for (let i = 0; i < size; i++) {
            perm[size + i] = perm[i];
        }
        function lattice(x, y) {
            return vals[perm[(perm[x & 255] + y) & 511] & 255];
        }
        function smooth(t) {
            return t * t * (3 - 2 * t);
        }
        function noise(x, y) {
            const xi = Math.floor(x);
            const yi = Math.floor(y);
            const tx = smooth(x - xi);
            const ty = smooth(y - yi);
            const a = lattice(xi, yi);
            const b = lattice(xi + 1, yi);
            const c = lattice(xi, yi + 1);
            const d = lattice(xi + 1, yi + 1);
            return a + (b - a) * tx + (c - a) * ty + (a - b - c + d) * tx * ty;
        }
        return function fbm(x, y) {
            let sum = 0;
            let amp = 0.5;
            let freq = 1;
            for (let o = 0; o < 4; o++) {
                sum += noise(x * freq, y * freq) * amp;
                amp *= 0.5;
                freq *= 2.03;
            }
            return sum / 0.9375;
        };
    }

    function pick(rng, list) {
        return list[Math.floor(rng() * list.length)];
    }

    function shuffle(list, rnd) {
        const r = rnd || Math.random;
        for (let i = list.length - 1; i > 0; i--) {
            const j = Math.floor(r() * (i + 1));
            const t = list[i];
            list[i] = list[j];
            list[j] = t;
        }
        return list;
    }

    /* =====================================================
       ПРИДУМАННЫЕ НАЗВАНИЯ
       ===================================================== */

    const SYL_START = ["Ал", "Бер", "Вал", "Гор", "Дан", "Ел", "Жар", "Зор", "Ил", "Кар", "Лор", "Мир",
        "Нор", "Ор", "Пел", "Рав", "Сол", "Тар", "Ул", "Фер", "Хал", "Шал", "Эр", "Яр", "Вес", "Дор",
        "Кел", "Мар", "Сев", "Тир", "Бра", "Гле", "Дра", "Кра", "Ста", "Тре", "Вла", "Ас", "Об", "Ин"];
    const SYL_MID = ["а", "о", "е", "и", "ан", "ен", "ор", "ар", "ил", "ер", "ав", "ин", "ол", "", "", ""];
    const SYL_END = ["ия", "ов", "ин", "ар", "ад", "ен", "ель", "ор", "ск", "град", "мир", "вин", "ния",
        "ра", "та", "ло", "ан", "он", "ея", "ис", "ум", "ет"];

    function makeNameGen(rng) {
        const used = new Set();
        return function () {
            for (let tries = 0; tries < 50; tries++) {
                const s = pick(rng, SYL_START);
                let m = pick(rng, SYL_MID);
                const e = pick(rng, SYL_END);
                const vowels = "аоеиуыэюяё";
                // Не ставим две гласные подряд на стыке
                if (m && vowels.indexOf(m[0]) >= 0 && vowels.indexOf(s[s.length - 1]) >= 0) {
                    m = m.slice(1);
                }
                let name = s + m + e;
                if (vowels.indexOf(name[name.length - 1]) >= 0 && vowels.indexOf(name[name.length - 2]) >= 0 &&
                    !/(ия|ея|ея)$/.test(name)) {
                    name = name.slice(0, -1);
                }
                if (name.length >= 4 && name.length <= 10 && !used.has(name)) {
                    used.add(name);
                    return name;
                }
            }
            return "Земля" + used.size;
        };
    }

    const GOVS = {
        monarchy: { name: "Монархия", title: "Королевство", note: "Порядок растёт быстрее" },
        republic: { name: "Республика", title: "Республика", note: "Доход больше на 15%" },
        tribes: { name: "Союз племён", title: "Союз племён", note: "Воины дешевле, людей больше" },
        theocracy: { name: "Теократия", title: "Священная земля", note: "Порядок растёт, единоверцы дружнее" }
    };

    const TERRAIN = {
        plains: { name: "Равнина", def: 0, dev: 3, food: 1.3 },
        forest: { name: "Лес", def: 0.15, dev: 2, food: 1.0 },
        hills: { name: "Холмы", def: 0.3, dev: 2, food: 0.85 },
        mountains: { name: "Горы", def: 0.6, dev: 1, food: 0.65 }
    };

    const FOCUS = {
        trade: { name: "Торговля", note: "Доход +20%" },
        army: { name: "Армия", note: "Людей для войска в полтора раза больше" },
        order: { name: "Порядок", note: "Порядок растёт на 2 в год" },
        growth: { name: "Рост", note: "Развитие провинций дешевле на 30%" }
    };

    // Ресурсы в провинциях: приносят доход, когда построен рудник
    // Ресурсы: стратегические (нужны войску и стройкам), ценные (монеты и довольство народа) и еда.
    // Чтобы добывать ресурс, в области нужна постройка (рудник, пастбище, лесопилка...).
    // Ресурс можно получить и по торговому договору от страны, которая его добывает
    const RESOURCES = {
        iron: { name: "Железная руда", mine: "Железный рудник", kind: "strategic", icon: "⛓", income: 3, cost: 40, note: "сила войска +6% за каждый рудник (до +30%), нужен для арбалетчиков" },
        horses: { name: "Лошади", mine: "Конные пастбища", kind: "strategic", icon: "🐎", income: 2, cost: 35, note: "без лошадей конница стоит вдвое дороже" },
        wood: { name: "Лес", mine: "Лесопилка", kind: "strategic", icon: "🪵", income: 2, cost: 25, note: "стройки быстрее на 20%, порты и корабли дешевле" },
        stone: { name: "Камень", mine: "Каменоломня", kind: "strategic", icon: "🪨", income: 2, cost: 30, note: "стены и рост городов дешевле на четверть" },
        gold: { name: "Золото", mine: "Золотой прииск", kind: "luxury", icon: "🥇", income: 7, cost: 70, note: "хороший доход" },
        silver: { name: "Серебро", mine: "Серебряный рудник", kind: "luxury", icon: "🥈", income: 5, cost: 55, note: "доход" },
        diamond: { name: "Алмазы", mine: "Алмазные копи", kind: "luxury", icon: "💎", income: 13, cost: 110, note: "большой доход" },
        salt: { name: "Соль", mine: "Солеварня", kind: "luxury", icon: "🧂", income: 4, cost: 35, note: "доход, народ доволен, провизия хранится дольше" },
        spices: { name: "Пряности", mine: "Плантации пряностей", kind: "luxury", icon: "🌶", income: 8, cost: 70, note: "большой доход, народ доволен" },
        silk: { name: "Шёлк", mine: "Шелковичные сады", kind: "luxury", icon: "🧵", income: 9, cost: 80, note: "большой доход, народ доволен" },
        wine: { name: "Вино", mine: "Виноградники", kind: "luxury", icon: "🍷", income: 4, cost: 40, note: "доход, народ доволен" },
        furs: { name: "Меха", mine: "Охотничьи угодья", kind: "luxury", icon: "🦊", income: 4, cost: 35, note: "доход, народ доволен" },
        fish: { name: "Рыба", mine: "Рыбацкая деревня", kind: "food", icon: "🐟", income: 2, cost: 20, note: "больше провизии" }
    };
    const RES_KEYS = Object.keys(RESOURCES);

    // Стройки идут во времени (в днях)
    const BUILDS = {
        develop: { name: "Город растёт", days: 210 },
        fort: { name: "Строятся стены", days: 300 },
        mine: { name: "Строится рудник", days: 240 },
        farm: { name: "Строится ферма", days: 150 },
        tport: { name: "Строится торговый порт", days: 180 },
        wport: { name: "Строится военный порт", days: 220 }
    };

    /* ---------- Порты и флот ---------- */

    // Торговый порт даёт торговые корабли: они приносят монеты, пока море не перекрыто врагом.
    // Военный порт строит военные корабли: флот стоит в море, бьётся с вражеским флотом,
    // перекрывает вражескую торговлю и помогает высадке войск
    const PORT_COST = { tport: 30, wport: 40 };
    const TSHIP_COST = 10;
    const WSHIP_COST = 12;
    const TSHIP_MAX = 3;
    const TSHIP_INCOME = 3;     // монет (в единицах казны) в год с одного торгового корабля
    const FLEET_HOP_HOURS = 12; // столько часов флот плывёт в соседнее море

    function seaNeighbors(G) {
        const geo = G.geo;
        if (geo.seaNb) {
            return geo.seaNb;
        }
        const nb = G.seas.map(function () { return new Set(); });
        const W = geo.W;
        const H = geo.H;
        const so = geo.seaOf;
        for (let y = 0; y < H; y++) {
            for (let x = 0; x < W; x++) {
                const i = y * W + x;
                const a = so[i];
                if (a < 0) {
                    continue;
                }
                if (x < W - 1) {
                    const b = so[i + 1];
                    if (b >= 0 && b !== a) {
                        nb[a].add(b);
                        nb[b].add(a);
                    }
                }
                if (y < H - 1) {
                    const b = so[i + W];
                    if (b >= 0 && b !== a) {
                        nb[a].add(b);
                        nb[b].add(a);
                    }
                }
            }
        }
        geo.seaNb = nb.map(function (set) { return Array.from(set); });
        return geo.seaNb;
    }

    // Путь флота по морям (список морей после текущего)
    function seaPath(G, from, to) {
        if (from === to) {
            return [];
        }
        const nb = seaNeighbors(G);
        const prev = new Int32Array(G.seas.length).fill(-1);
        prev[from] = from;
        const queue = [from];
        while (queue.length) {
            const z = queue.shift();
            if (z === to) {
                break;
            }
            nb[z].forEach(function (q) {
                if (prev[q] < 0) {
                    prev[q] = z;
                    queue.push(q);
                }
            });
        }
        if (prev[to] < 0) {
            return null;
        }
        const path = [];
        let c = to;
        while (c !== from) {
            path.unshift(c);
            c = prev[c];
        }
        return path;
    }

    function fleetsIn(G, sea) {
        return (G.fleets || []).filter(function (f) { return f.sea === sea && !f.path.length; });
    }

    // Сколько военных кораблей страны стоит в море
    function shipsIn(G, owner, sea) {
        return fleetsIn(G, sea).reduce(function (s, f) { return s + (f.owner === owner ? f.ships : 0); }, 0);
    }

    function enemyShipsIn(G, owner, sea) {
        return fleetsIn(G, sea).reduce(function (s, f) { return s + (atWar(G, owner, f.owner) ? f.ships : 0); }, 0);
    }

    // Море у порта перекрыто: враг держит там больше кораблей, чем мы
    function blockaded(G, p) {
        return p.sea.some(function (z) {
            const e = enemyShipsIn(G, p.owner, z);
            return e > 0 && e > shipsIn(G, p.owner, z);
        });
    }

    function tradeIncome(G, id) {
        let sum = 0;
        G.provinces.forEach(function (p) {
            if (p.owner === id && p.tport && !blockaded(G, p)) {
                sum += (p.tships || 0) * TSHIP_INCOME;
            }
        });
        return sum;
    }

    /* ---------- Полководцы ---------- */

    // Полководец ведёт войско в поле. Каждый уровень даёт +3% к силе войска (до 5 уровня, +15%).
    // При равных силах побеждает тот, у кого полководец сильнее; 6 против 7 решает число
    const GEN_COST = [15, 35, 70];
    const GEN_MAX = 5;
    const GEN_PER_LEVEL = 0.03;

    function genById(G, id) {
        return (G.generals || []).filter(function (g) { return g.id === id; })[0] || null;
    }

    function genOf(G, a) {
        return a && a.gen ? genById(G, a.gen) : null;
    }

    function genMult(G, a) {
        const g = genOf(G, a);
        return 1 + (g ? g.level * GEN_PER_LEVEL : 0);
    }

    function generalsOf(G, owner) {
        return (G.generals || []).filter(function (g) { return g.owner === owner; });
    }

    function freeGenerals(G, owner) {
        return generalsOf(G, owner).filter(function (g) { return !g.army; });
    }

    function newGeneral(G, owner, level) {
        G.generals = G.generals || [];
        const n = G.nations[owner];
        const base = PERSON_A[Math.floor(Math.random() * PERSON_A.length)] + PERSON_B[Math.floor(Math.random() * PERSON_B.length)];
        const g = { id: G.nextGen = (G.nextGen || 0) + 1, owner: owner, name: base, level: level, xp: 0, army: null, wins: 0 };
        G.generals.push(g);
        return g;
    }

    function hireGeneral(G, owner, level) {
        const n = G.nations[owner];
        level = Math.max(0, Math.min(GEN_COST.length - 1, level || 0));
        const cost = GEN_COST[level];
        if (n.gold < cost) {
            return { ok: false, why: "Не хватает монет: нужно " + money(cost) + "." };
        }
        if (generalsOf(G, owner).length >= 8) {
            return { ok: false, why: "Полководцев уже восемь, больше не прокормить." };
        }
        n.gold -= cost;
        return { ok: true, general: newGeneral(G, owner, level) };
    }

    function assignGeneral(G, owner, genId, armyId) {
        const g = genById(G, genId);
        const a = G.armies.filter(function (x) { return x.id === armyId; })[0];
        if (!g || g.owner !== owner || !a || a.owner !== owner) {
            return { ok: false, why: "Нельзя." };
        }
        if (a.gen) {
            const old = genById(G, a.gen);
            if (old) {
                old.army = null;
            }
        }
        if (g.army) {
            const prev = G.armies.filter(function (x) { return x.id === g.army; })[0];
            if (prev) {
                prev.gen = null;
            }
        }
        g.army = a.id;
        a.gen = g.id;
        return { ok: true };
    }

    function unassignGeneral(G, a) {
        const g = genOf(G, a);
        if (g) {
            g.army = null;
        }
        a.gen = null;
    }

    // Победа даёт опыт; уровень растёт за 2, 4, 6... побед
    function genWin(G, a) {
        const g = genOf(G, a);
        if (!g) {
            return;
        }
        g.wins = (g.wins || 0) + 1;
        g.xp += 1;
        if (g.level < GEN_MAX && g.xp >= 2 * (g.level + 1)) {
            g.xp = 0;
            g.level++;
            G.events.push({ type: "genup", owner: g.owner, name: g.name, level: g.level });
        }
    }

    // Войско разбито: полководец погибает или возвращается
    function genLost(G, a) {
        const g = genOf(G, a);
        if (!g) {
            return;
        }
        a.gen = null;
        g.army = null;
        if (Math.random() < 0.35) {
            G.generals.splice(G.generals.indexOf(g), 1);
            G.events.push({ type: "gendied", owner: g.owner, name: g.name });
            const on = G.nations[g.owner];
            if (on) {
                addLog(G, on.name + ": полководец " + g.name + (g.level ? " (" + g.level + " ур.)" : "") + " пал в бою вместе со своим войском.", "ruler", [g.owner]);
            }
        }
    }

    // ИИ: свободного полководца к самому большому войску
    function aiGenerals(G, id) {
        const free = freeGenerals(G, id).sort(function (a, b) { return b.level - a.level; });
        if (!free.length) {
            return;
        }
        G.armies.filter(function (a) { return a.owner === id && !a.gen && a.units >= 4; })
            .sort(function (a, b) { return b.units - a.units; }).forEach(function (a) {
                const g = free.shift();
                if (g) {
                    g.army = a.id;
                    a.gen = g.id;
                }
            });
    }

    /* ---------- Армии игрока: вывести в поле, разделить, распустить ---------- */

    // Вывести войско из города в поле. Такое войско (hold) не сливается с гарнизоном само
    function musterArmy(G, owner, pid, count) {
        const p = G.provinces[pid];
        if (p.owner !== owner || p.army <= 0) {
            return { ok: false, why: "В этом городе нет ваших отрядов." };
        }
        const units = Math.max(1, Math.min(p.army, Math.floor(count || p.army)));
        p.army -= units;
        const a = { id: G.nextArmy++, owner: owner, units: units, mix: cloneMix(p.mix), at: p.city, path: [], prog: 0, edge: 0, sea: false, dest: p.city, sup: 100, hold: true };
        G.armies.push(a);
        return { ok: true, army: a };
    }

    // Разделить войско пополам: вторая половина идёт тем же путём
    function splitArmy(G, owner, armyId) {
        const a = G.armies.filter(function (x) { return x.id === armyId; })[0];
        if (!a || a.owner !== owner) {
            return { ok: false, why: "Этого войска уже нет." };
        }
        if (a.units < 2) {
            return { ok: false, why: "Один отряд не разделить." };
        }
        const half = Math.floor(a.units / 2);
        a.units -= half;
        const b = { id: G.nextArmy++, owner: owner, units: half, mix: cloneMix(a.mix), at: a.at, path: a.path.slice(), prog: a.prog, edge: a.edge, sea: a.sea, dest: a.dest, sup: a.sup === undefined ? 100 : a.sup, hold: true };
        a.hold = true;
        G.armies.push(b);
        return { ok: true, army: b };
    }

    // Вернуть войско в гарнизон своего города
    function disbandArmy(G, owner, armyId) {
        const a = G.armies.filter(function (x) { return x.id === armyId; })[0];
        if (!a || a.owner !== owner) {
            return { ok: false, why: "Этого войска уже нет." };
        }
        const p = G.provinces[G.geo.subs[a.at].region];
        if (a.path.length || p.owner !== owner || a.at !== p.city) {
            return { ok: false, why: "Распустить можно только в своём городе, когда войско стоит." };
        }
        mergeInto(G, p, a);
        return { ok: true, pid: p.id };
    }

    /* ---------- Стража городов ---------- */

    // Стража (гарнизон) сидит в городе и не ходит в походы. Сама растёт до предела, стены поднимают предел
    function guardCap(G, p) {
        const cap = p.owner >= 0 && G.nations[p.owner] && G.nations[p.owner].capital === p.id ? 2 : 0;
        return 2 + p.fort * 2 + cap;
    }

    const GUARD_COST = 4;

    function hireGuard(G, owner, pid) {
        const p = G.provinces[pid];
        const n = G.nations[owner];
        if (p.owner !== owner) {
            return { ok: false, why: "Это не ваша провинция." };
        }
        const cap = guardCap(G, p);
        const k = Math.min(2, cap - (p.guard || 0));
        if (k <= 0) {
            return { ok: false, why: "Стража уже полная. Стены поднимут предел." };
        }
        if (n.gold < GUARD_COST * k) {
            return { ok: false, why: "Не хватает монет." };
        }
        n.gold -= GUARD_COST * k;
        p.guard = (p.guard || 0) + k;
        return { ok: true, count: k };
    }

    function guardMonth(G) {
        G.provinces.forEach(function (p) {
            if (p.owner >= 0 && (p.guard || 0) < guardCap(G, p) && Math.random() < 0.5) {
                p.guard = (p.guard || 0) + 1;
            }
        });
    }

    /* ---------- Торговые договоры ---------- */

    // Договор: обе страны торгуют и получают монеты каждый год
    function trading(G, a, b) {
        return Boolean(G.trades && G.trades[key(a, b)]);
    }

    function tradePartners(G, id) {
        return G.nations.filter(function (n) { return n.alive && n.id !== id && trading(G, id, n.id); });
    }

    // Торговый путь между столицами: по суше и морем через области
    function tradeRoute(G, a, b) {
        const ca = G.nations[a].capital;
        const cb = G.nations[b].capital;
        if (ca < 0 || cb < 0) {
            return null;
        }
        G._routes = G._routes || {};
        const k = key(a, b) + ":" + ca + ":" + cb;
        if (G._routes[k] !== undefined) {
            return G._routes[k];
        }
        const P = G.provinces;
        const prev = new Int32Array(P.length).fill(-1);
        prev[ca] = ca;
        const q = [ca];
        for (let h = 0; h < q.length && prev[cb] < 0; h++) {
            const u = q[h];
            const nexts = P[u].nb.concat(P[u].links.map(function (l) { return l.to; }));
            nexts.forEach(function (v) {
                if (prev[v] < 0) {
                    prev[v] = u;
                    q.push(v);
                }
            });
        }
        let path = null;
        if (prev[cb] >= 0) {
            path = [cb];
            let c = cb;
            while (c !== ca) {
                c = prev[c];
                path.unshift(c);
            }
        }
        G._routes[k] = path;
        return path;
    }

    // Путь перерезан: на нём область врага одной из сторон или там стоит вражеское войско
    function routeCut(G, a, b) {
        const now = monthIndex(G);
        if ((G.nations[a].tradeCutUntil || 0) > now || (G.nations[b].tradeCutUntil || 0) > now) {
            return true;
        }
        const path = tradeRoute(G, a, b);
        if (!path) {
            return true;
        }
        const S = G.geo.subs;
        const P = G.provinces;
        for (let i = 0; i < path.length; i++) {
            const o = P[path[i]].owner;
            if (o >= 0 && (atWar(G, a, o) || atWar(G, b, o))) {
                return true;
            }
        }
        const onPath = {};
        path.forEach(function (pid) { onPath[pid] = true; });
        return G.armies.some(function (x) {
            return onPath[S[x.at].region] && (atWar(G, a, x.owner) || atWar(G, b, x.owner));
        });
    }

    // Чем больше у партнёра ресурсов, которых нет у нас, тем выгоднее договор
    function tradeDealValue(G, partner, me) {
        let v = Math.min(8, 1.5 + sumDev(G, partner) * 0.08);
        if (me !== undefined && me >= 0) {
            const mine = minesOf(G, me);
            const theirs = minesOf(G, partner);
            let extra = 0;
            RES_KEYS.forEach(function (r) {
                if (theirs[r] > 0 && !mine[r]) {
                    extra += RESOURCES[r].kind === "luxury" ? 1.2 : 0.8;
                }
            });
            v += Math.min(6, extra);
        }
        return v;
    }

    function tradeDealIncome(G, id) {
        return tradePartners(G, id).reduce(function (s, m) {
            return s + (routeCut(G, id, m.id) ? 0 : tradeDealValue(G, m.id, id));
        }, 0);
    }

    function aiTradeAnswer(G, b, a) {
        if (atWar(G, a, b)) {
            return { yes: false, why: "Вы воюете." };
        }
        if (trading(G, a, b)) {
            return { yes: false, why: "Договор уже есть." };
        }
        const r = getRel(G, a, b);
        if (r < -10) {
            return { yes: false, why: "Они не хотят с вами торговать: плохие отношения." };
        }
        if (r >= 10 || allied(G, a, b)) {
            return { yes: true, why: "Они рады торговать." };
        }
        return r >= -10 && Math.random() < 0.6
            ? { yes: true, why: "Они согласны: торговля выгодна обоим." }
            : { yes: false, why: "Пока не доверяют вам. Подарок улучшит отношения." };
    }

    function makeTrade(G, a, b) {
        G.trades = G.trades || {};
        G.trades[key(a, b)] = G.turn;
        addRel(G, a, b, 8);
        addLog(G, "Торговый договор: " + G.nations[a].name + " и " + G.nations[b].name + ".", "peace", [a, b]);
        return { ok: true };
    }

    function endTrade(G, a, b, quiet) {
        if (!trading(G, a, b)) {
            return { ok: false, why: "Договора нет." };
        }
        delete G.trades[key(a, b)];
        if (!quiet) {
            addRel(G, a, b, -10);
            addLog(G, G.nations[a].name + " разрывает торговый договор с " + G.nations[b].name + ".", "info", [a, b]);
        }
        return { ok: true };
    }

    /* ---------- Мир с условиями ---------- */

    // Сколько надо заплатить врагу, чтобы он согласился на мир
    function peacePrice(G, a, b) {
        const score = warScore(G, b, a);
        return Math.max(10, Math.round(15 + score * 1.2));
    }

    // Сколько можно потребовать с проигрывающего врага
    function tributeOf(G, a, b) {
        const score = warScore(G, a, b);
        const B = G.nations[b];
        if (score < 15) {
            return 0;
        }
        return Math.max(5, Math.min(Math.floor(B.gold * 0.6), Math.round(score * 0.8)));
    }

    function peaceWithPayment(G, a, b) {
        const A = G.nations[a];
        const price = peacePrice(G, a, b);
        if (A.gold < price) {
            return { ok: false, why: "Нужно " + money(price) + ", столько нет." };
        }
        A.gold -= price;
        G.nations[b].gold += price;
        makePeace(G, a, b);
        return { ok: true, price: price };
    }

    function demandTribute(G, a, b) {
        const t = tributeOf(G, a, b);
        if (t <= 0) {
            return { ok: false, why: "Они ещё не проиграли: требовать нечего." };
        }
        const B = G.nations[b];
        B.gold -= t;
        G.nations[a].gold += t;
        makePeace(G, a, b);
        addRel(G, a, b, -10);
        return { ok: true, amount: t };
    }

    /* ---------- Довольство народа и гражданская война ---------- */

    // Куда тянется настроение народа (−100…+100) и почему
    function moodTarget(G, id) {
        const n = G.nations[id];
        const parts = [];
        let t = 20;
        parts.push(["Обычная жизнь", 20]);
        const wars = enemiesOf(G, id).length;
        if (wars) {
            parts.push(["Войны", -12 * wars]);
            t -= 12 * wars;
        }
        const eco = economy(G, id);
        if (n.weary >= 5) {
            const v = -Math.round(n.weary * 0.4);
            parts.push(["Усталость от войны", v]);
            t += v;
        }
        if (n.food <= 0 && eco.food < 0) {
            parts.push(["Голод", -40]);
            t -= 40;
        } else if (eco.food > 0) {
            parts.push(["Еды хватает", 5]);
            t += 5;
        }
        const lux = RES_KEYS.filter(function (r) { return RESOURCES[r].kind === "luxury" && hasRes(G, id, r); }).length;
        if (lux) {
            const v = Math.min(25, lux * 5);
            parts.push(["Ценные товары (" + lux + ")", v]);
            t += v;
        }
        const tr = tradePartners(G, id).length;
        if (tr) {
            const v = Math.min(15, tr * 5);
            parts.push(["Торговля", v]);
            t += v;
        } else {
            parts.push(["Нет торговли", -10]);
            t -= 10;
        }
        const st = Math.round((n.stability - 50) / 2);
        if (st) {
            parts.push(["Порядок", st]);
            t += st;
        }
        if (n.crisis > 0) {
            parts.push(["Кризис", -20]);
            t -= 20;
        }
        const count = ownedBy(G, id).length;
        if (count > 12) {
            const v = -Math.round((count - 12) * 1.5);
            parts.push(["Большая страна", v]);
            t += v;
        }
        if (n.focus === "order") {
            parts.push(["Курс на порядок", 10]);
            t += 10;
        }
        if (n.ruler && n.ruler.trait === "peacemaker") {
            parts.push(["Мирный правитель", 5]);
            t += 5;
        }
        return { target: Math.max(-130, Math.min(100, t)), parts: parts };
    }

    function moodMonth(G) {
        G.nations.forEach(function (n) {
            if (!n.alive) {
                return;
            }
            if (n.mood === undefined) {
                n.mood = 20;
            }
            const tg = moodTarget(G, n.id).target;
            n.mood = Math.max(-100, Math.min(100, n.mood + (tg - n.mood) * 0.12));
            if (n.mood < -50) {
                n.stability = Math.max(0, n.stability - 1);
            }
            if (n.mood <= -99 && ownedBy(G, n.id).length >= 3) {
                civilWar(G, n.id);
            }
        });
    }

    // Гражданская война: часть страны отделяется, к мятежникам уходит около 40% войска
    function civilWar(G, id) {
        const n = G.nations[id];
        const own = ownedBy(G, id).filter(function (p) { return p.id !== n.capital; });
        if (!own.length) {
            return;
        }
        const cap = G.provinces[n.capital] || own[0];
        own.sort(function (a, b) { return Math.hypot(b.x - cap.x, b.y - cap.y) - Math.hypot(a.x - cap.x, a.y - cap.y); });
        const take = own.slice(0, Math.max(1, Math.ceil(ownedBy(G, id).length * 0.4)));
        const main = take.slice().sort(function (a, b) { return b.dev - a.dev; })[0];
        const rid = G.nations.length;
        const gov = n.gov === "monarchy" ? "republic" : "monarchy";
        const rebel = makeNation(G, rid, main.name, gov, Math.random);
        rebel.ruler = makeRuler(G, rebel, Math.random, 25, 50);
        rebel.capital = main.id;
        rebel.gold = Math.round(n.gold * 0.4);
        n.gold -= rebel.gold;
        rebel.stability = 50;
        rebel.mood = 30;
        rebel.aggr = 0.7;
        G.nations.push(rebel);
        // Области уходят вместе с гарнизонами и стражей
        take.forEach(function (p) {
            p.owner = rid;
            p.build = null;
            p.subs.forEach(function (sid) {
                G.geo.subs[sid].occ = -1;
            });
            dirtyRegion(G, p.id);
        });
        // 40% войск в поле переходят к мятежникам
        G.armies.slice().forEach(function (a) {
            if (a.owner !== id) {
                return;
            }
            const k = Math.round(a.units * 0.4);
            if (k <= 0) {
                return;
            }
            a.units -= k;
            G.armies.push({ id: G.nextArmy++, owner: rid, units: k, mix: cloneMix(a.mix), at: a.at, path: [], prog: 0, edge: 0, sea: false, dest: a.at, sup: a.sup === undefined ? 100 : a.sup });
            if (a.units <= 0) {
                removeArmy(G, a);
            }
        });
        newGeneral(G, rid, 1);
        G.nations.forEach(function (m) {
            if (m.id !== rid) {
                setRel(G, rid, m.id, m.id === id ? -100 : 0);
            }
        });
        startWar(G, rid, id, true);
        n.mood = -30;
        n.stability = Math.max(20, n.stability);
        G._routes = {};
        addLog(G, "Гражданская война! В " + n.name + " народ восстал: " + rebel.name + " забирает " + take.length + " обл. и часть войска.", "bad", [id, rid]);
        G.events.push({ type: "civilwar", nation: id, rebel: rid });
    }

    /* ---------- Снабжение войск ---------- */

    // Сколько отрядов может прокормить область, если войско стоит в чужих землях
    function supplyCap(p) {
        return 4 + p.dev * 3 + Math.floor(p.pop / 3000) + (p.farm || 0) * 2;
    }

    // Расстояние (в областях) от каждой области до своих или союзных земель
    function supplyDist(G, owner) {
        const key = G.year * 400 + G.month * 31 + G.day;
        G._sup = G._sup || {};
        const c = G._sup[owner];
        if (c && c.key === key) {
            return c.d;
        }
        const P = G.provinces;
        const d = new Int16Array(P.length).fill(99);
        const q = [];
        P.forEach(function (p) {
            if (p.owner === owner || (p.owner >= 0 && allied(G, owner, p.owner))) {
                d[p.id] = 0;
                q.push(p.id);
            }
        });
        for (let h = 0; h < q.length; h++) {
            const u = q[h];
            P[u].nb.forEach(function (v) {
                if (d[v] > d[u] + 1) {
                    d[v] = d[u] + 1;
                    q.push(v);
                }
            });
        }
        G._sup[owner] = { key: key, d: d };
        return d;
    }

    // Снабжение войска: как меняется за день и почему
    function supplyInfo(G, a) {
        const S = G.geo.subs;
        const P = G.provinces;
        const p = P[S[a.at].region];
        const dist = supplyDist(G, a.owner)[p.id];
        const cap = supplyCap(p);
        let rate;
        let why;
        if (dist === 0) {
            rate = 10;
            why = "своя земля";
        } else if (dist === 1) {
            rate = a.units > cap ? -2 : 1;
            why = "у границы";
        } else {
            rate = -(3 + 3 * (dist - 1));
            why = "далеко от своих земель";
        }
        if (dist > 0 && a.units > cap) {
            rate -= 3;
            why += ", войско больше, чем край прокормит";
        }
        if (dist > 0 && S[a.at].occ === a.owner) {
            rate += 2;
        }
        if (dist > 0 && a.sea) {
            rate -= 2;
        }
        return { rate: rate, dist: dist, cap: cap, why: why, sup: a.sup === undefined ? 100 : a.sup };
    }

    // Сила войска с учётом снабжения: голодное войско бьётся хуже
    function supplyMult(a) {
        const s = a.sup === undefined ? 100 : a.sup;
        return 0.6 + 0.4 * s / 100;
    }

    // Раз в день: запасы войск в поле, голод и потери от него
    function supplyDay(G) {
        G.armies.slice().forEach(function (a) {
            if (G.armies.indexOf(a) < 0) {
                return;
            }
            const info = supplyInfo(G, a);
            const before = info.sup;
            a.sup = Math.max(0, Math.min(100, before + info.rate));
            if (a.sup < 30) {
                let loss = 0;
                if (a.sup === 0) {
                    loss = Math.max(1, Math.round(a.units * 0.02));
                } else if (Math.random() < (30 - a.sup) / 60) {
                    loss = 1;
                }
                if (loss) {
                    a.units -= loss;
                    if (a.units <= 0) {
                        removeArmy(G, a);
                        G.events.push({ type: "starved", owner: a.owner, sub: a.at });
                        return;
                    }
                }
            }
            if (before >= 30 && a.sup < 30) {
                G.events.push({ type: "lowsupply", owner: a.owner, army: a.id });
            }
        });
    }

    // Высадка с моря: без своего флота у берега войско бьётся слабее
    function landingMult(G, owner, pid) {
        const p = G.provinces[pid];
        return p.sea.some(function (z) { return shipsIn(G, owner, z) > 0; }) ? 1 : 0.7;
    }

    function buyTradeShip(G, id, pid) {
        const n = G.nations[id];
        const p = G.provinces[pid];
        if (p.owner !== id || !p.tport) {
            return { ok: false, why: "Здесь нет вашего торгового порта." };
        }
        if ((p.tships || 0) >= TSHIP_MAX) {
            return { ok: false, why: "В порту уже " + TSHIP_MAX + " торговых корабля." };
        }
        if (n.gold < TSHIP_COST) {
            return { ok: false, why: "Не хватает монет: нужно " + money(TSHIP_COST) + "." };
        }
        n.gold -= TSHIP_COST;
        p.tships = (p.tships || 0) + 1;
        return { ok: true };
    }

    // Военные корабли: сразу выходят в море у порта и встают к своему флоту
    function buildWarships(G, id, pid, count) {
        const n = G.nations[id];
        const p = G.provinces[pid];
        if (p.owner !== id || !p.wport) {
            return { ok: false, why: "Здесь нет вашего военного порта." };
        }
        const wc = wshipCost(G, id);
        const k = Math.min(count, Math.floor(n.gold / wc));
        if (k <= 0) {
            return { ok: false, why: "Не хватает монет: корабль стоит " + money(wc) + "." };
        }
        n.gold -= k * wc;
        const sea = p.sea[0];
        G.fleets = G.fleets || [];
        let f = G.fleets.filter(function (x) { return x.owner === id && x.sea === sea && !x.path.length; })[0];
        if (!f) {
            f = { id: G.nextFleet = (G.nextFleet || 0) + 1, owner: id, ships: 0, sea: sea, path: [], prog: 0, home: pid };
            G.fleets.push(f);
        }
        f.ships += k;
        return { ok: true, count: k, fleet: f };
    }

    // Десант: войско садится на свой флот у берега и высаживается на другом берегу
    const CARGO_PER_SHIP = 4;

    function cargoUnits(f) {
        return (f.cargo || []).reduce(function (s, a) { return s + a.units; }, 0);
    }

    function cargoSpace(f) {
        return f.ships * CARGO_PER_SHIP - cargoUnits(f);
    }

    // Свои флоты, на которые может сесть войско (стоят в море у его берега)
    function boardable(G, a) {
        const S = G.geo.subs;
        const sb = S[a.at];
        if (a.path.length || !sb.coastal) {
            return [];
        }
        const p = G.provinces[sb.region];
        return (G.fleets || []).filter(function (f) {
            return f.owner === a.owner && !f.path.length && p.sea.indexOf(f.sea) >= 0 && cargoSpace(f) >= a.units;
        });
    }

    function embark(G, owner, armyId, fleetId) {
        const a = G.armies.filter(function (x) { return x.id === armyId; })[0];
        const f = (G.fleets || []).filter(function (x) { return x.id === fleetId; })[0];
        if (!a || !f || a.owner !== owner || f.owner !== owner) {
            return { ok: false, why: "Нельзя." };
        }
        if (boardable(G, a).indexOf(f) < 0) {
            return { ok: false, why: "Флот должен стоять в море у этого берега, а на кораблях хватать места (" + String(CARGO_PER_SHIP * SOLDIERS).replace(/\B(?=(\d{3})+(?!\d))/g, " ") + " воинов на корабль)." };
        }
        G.armies.splice(G.armies.indexOf(a), 1);
        a.path = [];
        a.prog = 0;
        f.cargo = f.cargo || [];
        f.cargo.push(a);
        return { ok: true };
    }

    // Высадка на берег области pid: бой, если там враг или вольные земли
    function disembark(G, owner, fleetId, pid) {
        const f = (G.fleets || []).filter(function (x) { return x.id === fleetId; })[0];
        if (!f || f.owner !== owner || !(f.cargo || []).length) {
            return { ok: false, why: "На флоте нет войск." };
        }
        if (f.path.length) {
            return { ok: false, why: "Флот ещё плывёт." };
        }
        const p = G.provinces[pid];
        if (p.sea.indexOf(f.sea) < 0) {
            return { ok: false, why: "Эта земля не на берегу моря, где стоит флот." };
        }
        const o = p.owner;
        if (o >= 0 && o !== owner && !allied(G, owner, o) && !atWar(G, owner, o)) {
            return { ok: false, why: "Высаживаться на землю чужой страны можно только на войне." };
        }
        const S = G.geo.subs;
        const z = G.seas[f.sea];
        let best = -1;
        let bd = Infinity;
        p.subs.forEach(function (sid) {
            const sb = S[sid];
            if (!sb.coastal) {
                return;
            }
            const d = Math.hypot(sb.x - z.x, sb.y - z.y);
            if (d < bd) {
                bd = d;
                best = sid;
            }
        });
        if (best < 0) {
            best = p.city;
        }
        const list = f.cargo;
        f.cargo = [];
        let landed = 0;
        list.forEach(function (a) {
            a.at = best;
            a.path = [best];
            a.prog = 0;
            a.edge = 0;
            a.sea = true;
            a.hold = true;
            G.armies.push(a);
            arrive(G, a);
            if (G.armies.indexOf(a) >= 0) {
                a.sea = false;
                landed += a.units;
            }
        });
        return { ok: true, sub: best, landed: landed };
    }

    function moveFleet(G, id, fleetId, to) {
        const f = (G.fleets || []).filter(function (x) { return x.id === fleetId; })[0];
        if (!f || f.owner !== id) {
            return { ok: false, why: "Этого флота уже нет." };
        }
        const from = f.path.length ? f.path[0] : f.sea;
        const path = seaPath(G, from, to);
        if (!path) {
            return { ok: false, why: "Туда флоту не доплыть." };
        }
        if (f.path.length) {
            f.path = [f.path[0]].concat(path);
        } else {
            f.path = path;
            f.prog = 0;
        }
        return { ok: true, hours: Math.max(0, f.path.length * FLEET_HOP_HOURS - f.prog) };
    }

    // Флоты плывут, а стоящие рядом сливаются
    function fleetHour(G) {
        const F = G.fleets || [];
        F.slice().forEach(function (f) {
            if (!f.path.length) {
                return;
            }
            f.prog += 1;
            if (f.prog >= FLEET_HOP_HOURS) {
                f.sea = f.path.shift();
                f.prog = 0;
                if (!f.path.length) {
                    const mate = F.filter(function (x) { return x !== f && x.owner === f.owner && x.sea === f.sea && !x.path.length; })[0];
                    if (mate) {
                        mate.ships += f.ships;
                        mate.cargo = (mate.cargo || []).concat(f.cargo || []);
                        F.splice(F.indexOf(f), 1);
                    }
                }
            }
        });
    }

    // Раз в день: морские сражения между флотами воюющих стран
    function seaBattles(G) {
        const F = G.fleets || [];
        G.seas.forEach(function (z) {
            const here = F.filter(function (f) { return f.sea === z.id && !f.path.length && f.ships > 0; });
            for (let i = 0; i < here.length; i++) {
                for (let j = i + 1; j < here.length; j++) {
                    const a = here[i];
                    const b = here[j];
                    if (a.ships <= 0 || b.ships <= 0 || !atWar(G, a.owner, b.owner)) {
                        continue;
                    }
                    const la = Math.min(a.ships, Math.max(1, Math.round(b.ships * 0.3 * (0.6 + Math.random() * 0.8))));
                    const lb = Math.min(b.ships, Math.max(1, Math.round(a.ships * 0.3 * (0.6 + Math.random() * 0.8))));
                    a.ships -= la;
                    b.ships -= lb;
                    G.events.push({ type: "seabattle", sea: z.id, a: a.owner, b: b.owner, la: la, lb: lb });
                    if (a.ships <= 0 || b.ships <= 0) {
                        const win = a.ships > 0 ? a.owner : b.ships > 0 ? b.owner : -1;
                        if (win >= 0) {
                            addLog(G, "Морской бой в " + z.name + ": " + G.nations[win].name + " разбивает флот " +
                                G.nations[win === a.owner ? b.owner : a.owner].name + ".", "war", [a.owner, b.owner]);
                        }
                    }
                }
            }
        });
        F.forEach(function (f) {
            // Утонули корабли: войско на борту гибнет вместе с ними, места меньше — часть войска тоже
            if (f.cargo && f.cargo.length) {
                let over = Math.max(0, cargoUnits(f) - Math.max(0, f.ships) * CARGO_PER_SHIP);
                f.cargo = f.cargo.filter(function (a) {
                    if (over <= 0) {
                        return true;
                    }
                    const k = Math.min(a.units, over);
                    a.units -= k;
                    over -= k;
                    if (a.units <= 0) {
                        genLost(G, a);
                        return false;
                    }
                    return true;
                });
            }
        });
        G.fleets = F.filter(function (f) { return f.ships > 0 && G.nations[f.owner] && G.nations[f.owner].alive; });
    }

    // ИИ: порты, корабли и флот
    function aiNavy(G, id) {
        const n = G.nations[id];
        const own = ownedBy(G, id).filter(function (p) { return p.coastal; });
        if (!own.length) {
            return;
        }
        const wars = enemiesOf(G, id);
        // Торговый порт в самом развитом прибрежном городе
        if (!wars.length && n.gold > 55 && Math.random() < 0.35) {
            const tp = own.filter(function (p) { return !p.tport && !p.build; }).sort(function (a, b) { return b.dev - a.dev; })[0];
            if (tp && own.filter(function (p) { return p.tport; }).length < 2) {
                startBuild(G, id, tp.id, "tport");
            }
        }
        own.forEach(function (p) {
            if (p.tport && (p.tships || 0) < 2 && n.gold > 45 && Math.random() < 0.3) {
                buyTradeShip(G, id, p.id);
            }
        });
        // Военный порт, когда рядом война
        const wp = own.filter(function (p) { return p.wport; });
        if (!wp.length && (wars.length || n.aggr > 0.6) && n.gold > 50 && Math.random() < 0.3) {
            const cand = own.filter(function (p) { return !p.build; }).sort(function (a, b) { return b.dev - a.dev; })[0];
            if (cand) {
                startBuild(G, id, cand.id, "wport");
            }
        }
        const ships = (G.fleets || []).reduce(function (s, f) { return s + (f.owner === id ? f.ships : 0); }, 0);
        if (wp.length && ships < 2 + Math.floor(sumDev(G, id) / 6) && n.gold > (wars.length ? 25 : 60)) {
            buildWarships(G, id, wp[0].id, wars.length ? 2 : 1);
        }
        // На войне флот идёт туда, где враг слабее, или защищает свой берег
        if (wars.length) {
            (G.fleets || []).filter(function (f) { return f.owner === id && !f.path.length; }).forEach(function (f) {
                const nb = seaNeighbors(G)[f.sea].concat([f.sea]);
                let best = -1;
                let score = 0;
                nb.forEach(function (z) {
                    const e = enemyShipsIn(G, id, z);
                    const enemyCoast = G.seas[z].coast.some(function (pid) { return wars.indexOf(G.provinces[pid].owner) >= 0; });
                    const sc = (e > 0 && e < f.ships ? 3 : 0) + (enemyCoast ? 1 : 0) - (e >= f.ships ? 5 : 0);
                    if (sc > score) {
                        score = sc;
                        best = z;
                    }
                });
                if (best >= 0 && best !== f.sea) {
                    moveFleet(G, id, f.id, best);
                }
            });
        }
    }

    // Деньги и войска показываются крупнее: 1 единица казны = 100 монет, 1 отряд = 100 воинов
    const COIN = 100;
    // В одном отряде тысяча воинов. Всего у страны не больше 1000 отрядов (миллион воинов)
    const SOLDIERS = 1000;
    const MAX_UNITS = 1000;

    function money(x) {
        return String(Math.round(x * COIN)).replace(/\B(?=(\d{3})+(?!\d))/g, " ") + " монет";
    }

    // Рода войск: сила в нападении и обороне, цена за отряд
    const TROOPS = {
        sword: { name: "Мечники", cost: 3, atk: 1.0, def: 1.0, note: "надёжны везде" },
        spear: { name: "Копейщики", cost: 2.5, atk: 0.85, def: 1.25, note: "держат конницу, хороши в обороне" },
        bow: { name: "Лучники", cost: 3, atk: 0.9, def: 1.2, note: "сильны на стенах и в обороне" },
        xbow: { name: "Арбалетчики", cost: 4, atk: 1.25, def: 1.1, note: "пробивают латы, нужен железный рудник" },
        horse: { name: "Конница", cost: 6, atk: 1.5, def: 0.85, note: "быстрая и мощная в атаке, боится копий" }
    };
    const TROOP_KEYS = Object.keys(TROOPS);

    const GOV_MIX = {
        monarchy: { sword: 0.4, spear: 0.3, bow: 0.15, xbow: 0, horse: 0.15 },
        republic: { sword: 0.25, spear: 0.35, bow: 0.3, xbow: 0, horse: 0.1 },
        tribes: { sword: 0.15, spear: 0.2, bow: 0.35, xbow: 0, horse: 0.3 },
        theocracy: { sword: 0.35, spear: 0.35, bow: 0.2, xbow: 0, horse: 0.1 },
        free: { sword: 0, spear: 0.5, bow: 0.5, xbow: 0, horse: 0 }
    };

    function cloneMix(m) {
        const o = {};
        TROOP_KEYS.forEach(function (k) {
            o[k] = m && m[k] ? m[k] : 0;
        });
        return o;
    }

    function blendMix(m1, n1, m2, n2) {
        const t = n1 + n2;
        if (t <= 0) {
            return cloneMix(m2 || m1);
        }
        const o = {};
        TROOP_KEYS.forEach(function (k) {
            o[k] = ((m1 && m1[k] || 0) * n1 + (m2 && m2[k] || 0) * n2) / t;
        });
        return o;
    }

    function oneTroop(type) {
        const o = cloneMix(null);
        o[type] = 1;
        return o;
    }

    function mixAtk(m) {
        let s = 0;
        TROOP_KEYS.forEach(function (k) {
            s += (m[k] || 0) * TROOPS[k].atk;
        });
        return s || 1;
    }

    function mixDef(m) {
        let s = 0;
        TROOP_KEYS.forEach(function (k) {
            s += (m[k] || 0) * TROOPS[k].def;
        });
        return s || 1;
    }

    // Кто кого бьёт: конница против стрелков, копья против конницы, арбалеты против мечей
    function counter(att, def) {
        return 1 + 0.5 * (att.horse || 0) * ((def.bow || 0) + (def.xbow || 0)) - 0.5 * (att.horse || 0) * (def.spear || 0) +
            0.25 * (att.xbow || 0) * (def.sword || 0);
    }

    function mixSpeed(m) {
        return 1 + Math.max(0, ((m && m.horse) || 0) - 0.4) * 0.9;
    }

    function mainTroop(m) {
        let best = "sword";
        let v = -1;
        TROOP_KEYS.forEach(function (k) {
            if ((m[k] || 0) > v) {
                v = m[k] || 0;
                best = k;
            }
        });
        return best;
    }

    const RULER_TITLE = {
        monarchy: "Монарх",
        republic: "Консул",
        tribes: "Вождь",
        theocracy: "Первосвященник"
    };

    const TRAITS = {
        commander: { name: "Полководец", note: "войска в бою сильнее на 10%" },
        builder: { name: "Строитель", note: "стройки быстрее на 25%" },
        treasurer: { name: "Казначей", note: "доход больше на 10%" },
        peacemaker: { name: "Миротворец", note: "порядок растёт быстрее" }
    };

    const PERSON_A = ["Ар", "Бо", "Ве", "Да", "Ел", "За", "Ил", "Ка", "Ле", "Ми", "Но", "Ор", "Ра", "Се", "Та",
        "Ул", "Фе", "Эр", "Яр", "Ви", "Го", "Лу", "Ти", "Мо"];
    const PERSON_B = ["вин", "дар", "мир", "слав", "рон", "лен", "тан", "гор", "мар", "вет", "рис", "дем",
        "сан", "нор", "вид", "лан", "рет", "мон"];

    function makeRuler(G, n, rng, ageMin, ageMax) {
        const r = rng || Math.random;
        const base = PERSON_A[Math.floor(r() * PERSON_A.length)] + PERSON_B[Math.floor(r() * PERSON_B.length)];
        n.names = n.names || {};
        n.names[base] = (n.names[base] || 0) + 1;
        const num = n.names[base];
        const romans = ["", "", " II", " III", " IV", " V", " VI", " VII", " VIII", " IX", " X"];
        const keys = Object.keys(TRAITS);
        return {
            name: base + (num < romans.length ? romans[num] : " " + num),
            born: G.year - Math.floor((ageMin || 20) + r() * ((ageMax || 50) - (ageMin || 20))),
            since: G.year,
            trait: keys[Math.floor(r() * keys.length)]
        };
    }

    const SIZES = {
        small: { name: "Малый", w: 1000, h: 620, provinces: 100, nations: 9, continents: 3 },
        medium: { name: "Средний", w: 1220, h: 760, provinces: 150, nations: 14, continents: 4 },
        large: { name: "Большой", w: 1440, h: 900, provinces: 220, nations: 20, continents: 5 },
        global: { name: "Глобальный", w: 1900, h: 1180, provinces: 360, nations: 30, continents: 7 }
    };

    /* =====================================================
       СОЗДАНИЕ МИРА
       ===================================================== */

    // geoVer 2: острова. Старые сохранения (geoVer 1) строят карту по-старому
    function generateGeography(seed, sizeKey, geoVer) {
        const isles = (geoVer || 3) >= 2;
        const ragged = (geoVer || 3) >= 3;
        const size = SIZES[sizeKey] || SIZES.medium;
        const rng = makeRng(seed);
        const W = size.w;
        const H = size.h;
        const N = W * H;
        const fbm = makeNoise(rng);

        // Материки: несколько «пятен» суши, разнесённых по карте, плюс шум,
        // чтобы берега были неровными. Между пятнами прорезаются проливы.
        const conts = [];
        const k = size.continents + Math.floor(rng() * 2);
        for (let i = 0; i < k; i++) {
            let bestP = null;
            let bestD = -1;
            for (let t = 0; t < 30; t++) {
                const cx = W * (0.16 + rng() * 0.68);
                const cy = H * (0.2 + rng() * 0.6);
                let dmin = Infinity;
                conts.forEach(function (c) {
                    dmin = Math.min(dmin, Math.hypot((cx - c.x) / W, (cy - c.y) / H));
                });
                if (dmin > bestD) {
                    bestD = dmin;
                    bestP = { x: cx, y: cy };
                }
            }
            conts.push({
                x: bestP.x,
                y: bestP.y,
                r: W * (0.12 + rng() * 0.07),
                sx: 0.75 + rng() * 0.6,
                sy: 0.75 + rng() * 0.6
            });
        }
        // Крупные острова: маленькие «материки» вдали от больших, проливы отделяют их
        const bigK = !isles ? 0 : 1 + (size.continents >= 4 ? 1 : 0) + (rng() < 0.5 ? 1 : 0);
        for (let i = 0; i < bigK; i++) {
            let bestP = null;
            let bestD = -1;
            for (let t = 0; t < 40; t++) {
                const cx = W * (0.12 + rng() * 0.76);
                const cy = H * (0.14 + rng() * 0.72);
                let dmin = Infinity;
                conts.forEach(function (c) {
                    dmin = Math.min(dmin, Math.hypot((cx - c.x) / W, (cy - c.y) / H) - (c.isle ? 0 : c.r / W * 0.6));
                });
                if (dmin > bestD) {
                    bestD = dmin;
                    bestP = { x: cx, y: cy };
                }
            }
            conts.push({
                x: bestP.x,
                y: bestP.y,
                r: W * (0.05 + rng() * 0.02),
                sx: 0.8 + rng() * 0.5,
                sy: 0.8 + rng() * 0.5,
                isle: true
            });
        }
        const elev = new Float32Array(N);
        const scale = 6 / W;
        const edge = W * 0.12;
        for (let y = 0; y < H; y++) {
            for (let x = 0; x < W; x++) {
                let best = -9;
                let second = -9;
                for (let c = 0; c < conts.length; c++) {
                    const ct = conts[c];
                    const dx = (x - ct.x) / ct.sx;
                    const dy = (y - ct.y) / ct.sy;
                    const v = 1 - Math.sqrt(dx * dx + dy * dy) / ct.r;
                    if (v > best) {
                        second = best;
                        best = v;
                    } else if (v > second) {
                        second = v;
                    }
                }
                const n = fbm(x * scale, y * scale);
                let e = best + (n - 0.5) * 1.15;
                // Пролив там, где два материка почти одинаково близко
                const gap = best - second;
                if (gap < 0.3) {
                    e -= (1 - gap / 0.3) * 0.45;
                }
                const d = Math.min(x, y, W - 1 - x, H - 1 - y);
                if (d < edge) {
                    const f = 1 - d / edge;
                    e -= f * f * 1.6;
                }
                elev[y * W + x] = e;
            }
        }

        // Порог суши: примерно 42% карты
        const sample = [];
        for (let i = 0; i < N; i += 37) {
            sample.push(elev[i]);
        }
        sample.sort(function (a, b) { return a - b; });
        const thr = sample[Math.floor(sample.length * (isles ? 0.61 : 0.58))];
        const land = new Uint8Array(N);
        let landCount = 0;
        for (let i = 0; i < N; i++) {
            if (elev[i] > thr) {
                land[i] = 1;
                landCount++;
            }
        }

        // Острова: мелкие у берегов каждого материка и несколько крупных в открытом море
        const s0 = Math.sqrt(landCount / size.provinces) * 0.97;
        const islands = [];

        function waterAround(cx, cy, dist) {
            const m = 12;
            if (cx < m + dist || cy < m + dist || cx > W - 1 - m - dist || cy > H - 1 - m - dist) {
                return false;
            }
            for (let ring = 0; ring <= 3; ring++) {
                const rr = dist * ring / 3;
                const steps = ring === 0 ? 1 : 10 + ring * 6;
                for (let a = 0; a < steps; a++) {
                    const ang = a / steps * Math.PI * 2;
                    const x = Math.round(cx + Math.cos(ang) * rr);
                    const y = Math.round(cy + Math.sin(ang) * rr);
                    if (land[y * W + x]) {
                        return false;
                    }
                }
            }
            return true;
        }

        function stampIsland(cx, cy, r, rough) {
            const sx = 0.8 + rng() * 0.45;
            const sy = 0.8 + rng() * 0.45;
            const ext = Math.ceil(r * 1.6);
            for (let y = Math.max(0, Math.floor(cy - ext)); y <= Math.min(H - 1, cy + ext); y++) {
                for (let x = Math.max(0, Math.floor(cx - ext)); x <= Math.min(W - 1, cx + ext); x++) {
                    const d = Math.hypot((x - cx) / sx, (y - cy) / sy) / r;
                    const v = 1 - d + (fbm(x * scale * 3.2, y * scale * 3.2) - 0.5) * rough;
                    const i = y * W + x;
                    if (v > 0 && !land[i]) {
                        land[i] = 1;
                        landCount++;
                    }
                }
            }
            islands.push({ x: Math.round(cx), y: Math.round(cy), r: r });
        }

        // Мелкие острова вокруг каждого материка
        conts.forEach(function (ct) {
            if (!isles) {
                return;
            }
            const want = ct.isle ? 1 : 3 + Math.floor(rng() * 3);
            let made = 0;
            for (let t = 0; t < 250 && made < want; t++) {
                const r = s0 * (0.55 + rng() * 0.3);
                const ang = rng() * Math.PI * 2;
                const far = ct.r * (0.9 + rng() * 1.0);
                const cx = ct.x + Math.cos(ang) * far * ct.sx;
                const cy = ct.y + Math.sin(ang) * far * ct.sy;
                if (waterAround(cx, cy, r * 1.2 + s0 * 0.55)) {
                    if (ragged) {
                        // Неровный остров из нескольких наплывов
                        const parts = 2 + Math.floor(rng() * 2);
                        const a0 = rng() * Math.PI * 2;
                        stampIsland(cx, cy, r * 0.8, 1.0);
                        for (let q = 1; q < parts; q++) {
                            const a = a0 + q * (Math.PI * 2 / parts) + (rng() - 0.5);
                            stampIsland(cx + Math.cos(a) * r * 0.55, cy + Math.sin(a) * r * 0.55, r * (0.45 + rng() * 0.25), 1.0);
                            islands.pop();
                        }
                    } else {
                        stampIsland(cx, cy, r, 0.4);
                    }
                    made++;
                }
            }
        });
        // Точки-центры провинций (на суше) и морей (на воде)
        const s = Math.sqrt(landCount / size.provinces) * 0.97;
        const seaS = s * 2.6;

        function jitterPoints(step, wantLand) {
            const pts = [];
            for (let gy = 0; gy < H / step; gy++) {
                for (let gx = 0; gx < W / step; gx++) {
                    const x = Math.floor((gx + 0.5 + (rng() - 0.5) * 0.85) * step);
                    const y = Math.floor((gy + 0.5 + (rng() - 0.5) * 0.85) * step);
                    if (x < 0 || y < 0 || x >= W || y >= H) {
                        continue;
                    }
                    if (land[y * W + x] === (wantLand ? 1 : 0)) {
                        pts.push({ x: x, y: y });
                    }
                }
            }
            return pts;
        }

        const landSeeds = jitterPoints(s, true);
        // У каждого острова есть своя провинция: центр острова — тоже точка
        islands.forEach(function (isl) {
            if (!land[isl.y * W + isl.x]) {
                return;
            }
            const near = landSeeds.some(function (p) { return Math.hypot(p.x - isl.x, p.y - isl.y) < s * 0.6; });
            if (!near) {
                landSeeds.push({ x: isl.x, y: isl.y });
            }
        });
        const seaSeeds = jitterPoints(seaS, false);

        // Каждую клетку отдаём ближайшему центру того же типа
        function assign(seeds, step, isLand, out) {
            const bw = Math.ceil(W / step) + 1;
            const bh = Math.ceil(H / step) + 1;
            const buckets = new Array(bw * bh);
            seeds.forEach(function (p, i) {
                const b = Math.floor(p.y / step) * bw + Math.floor(p.x / step);
                (buckets[b] = buckets[b] || []).push(i);
            });
            const maxD = (step * 2.4) * (step * 2.4);
            for (let y = 0; y < H; y++) {
                for (let x = 0; x < W; x++) {
                    const idx = y * W + x;
                    if (land[idx] !== (isLand ? 1 : 0)) {
                        continue;
                    }
                    const bx = Math.floor(x / step);
                    const by = Math.floor(y / step);
                    let best = -1;
                    let bestD = Infinity;
                    for (let oy = -2; oy <= 2; oy++) {
                        const yy = by + oy;
                        if (yy < 0 || yy >= bh) {
                            continue;
                        }
                        for (let ox = -2; ox <= 2; ox++) {
                            const xx = bx + ox;
                            if (xx < 0 || xx >= bw) {
                                continue;
                            }
                            const list = buckets[yy * bw + xx];
                            if (!list) {
                                continue;
                            }
                            for (let j = 0; j < list.length; j++) {
                                const p = seeds[list[j]];
                                const dx = p.x - x;
                                const dy = p.y - y;
                                const dd = dx * dx + dy * dy;
                                if (dd < bestD) {
                                    bestD = dd;
                                    best = list[j];
                                }
                            }
                        }
                    }
                    if (isLand && (best < 0 || bestD > maxD)) {
                        // Крошечный клочок суши вдали от всех: пусть будет морем
                        land[idx] = 0;
                        out[idx] = -1;
                        continue;
                    }
                    if (best < 0) {
                        // Запасной путь: ищем по всем морям
                        for (let j = 0; j < seeds.length; j++) {
                            const dx = seeds[j].x - x;
                            const dy = seeds[j].y - y;
                            const dd = dx * dx + dy * dy;
                            if (dd < bestD) {
                                bestD = dd;
                                best = j;
                            }
                        }
                    }
                    out[idx] = best;
                }
            }
        }

        const provOf = new Int32Array(N).fill(-1);
        const seaOf = new Int32Array(N).fill(-1);
        assign(landSeeds, s, true, provOf);
        assign(seaSeeds, seaS, false, seaOf);

        // Клетки суши, ставшие морем, отдаём соседнему морю
        function fillSea() {
            let left = true;
            let guard = 0;
            while (left && guard++ < 50) {
                left = false;
                for (let i = 0; i < N; i++) {
                    if (land[i] || seaOf[i] >= 0) {
                        continue;
                    }
                    const x = i % W;
                    const nb = [i - 1, i + 1, i - W, i + W];
                    let found = -1;
                    for (let j = 0; j < 4; j++) {
                        const q = nb[j];
                        if (q < 0 || q >= N || (j < 2 && Math.floor(q / W) !== Math.floor(i / W))) {
                            continue;
                        }
                        if (!land[q] && seaOf[q] >= 0) {
                            found = seaOf[q];
                            break;
                        }
                    }
                    if (found >= 0) {
                        seaOf[i] = found;
                    } else {
                        left = true;
                    }
                    void x;
                }
            }
        }
        fillSea();

        // Размер провинций и соседи
        function measure(count) {
            const cells = new Int32Array(count);
            const nbs = [];
            for (let i = 0; i < count; i++) {
                nbs.push(new Set());
            }
            for (let y = 0; y < H; y++) {
                for (let x = 0; x < W; x++) {
                    const i = y * W + x;
                    const p = provOf[i];
                    if (p < 0) {
                        continue;
                    }
                    cells[p]++;
                    if (x + 1 < W) {
                        const q = provOf[i + 1];
                        if (q >= 0 && q !== p) {
                            nbs[p].add(q);
                            nbs[q].add(p);
                        }
                    }
                    if (y + 1 < H) {
                        const q = provOf[i + W];
                        if (q >= 0 && q !== p) {
                            nbs[p].add(q);
                            nbs[q].add(p);
                        }
                    }
                }
            }
            return { cells: cells, nbs: nbs };
        }

        // Слишком маленькие провинции присоединяем к соседям
        let count = landSeeds.length;
        let m = measure(count);
        const avg = landCount / Math.max(1, count);
        const remap = new Int32Array(count);
        for (let i = 0; i < count; i++) {
            remap[i] = i;
        }
        const order = [];
        for (let i = 0; i < count; i++) {
            order.push(i);
        }
        order.sort(function (a, b) { return m.cells[a] - m.cells[b]; });
        function root(i) {
            while (remap[i] !== i) {
                i = remap[i];
            }
            return i;
        }
        const size2 = Array.from(m.cells);
        order.forEach(function (p) {
            if (size2[root(p)] === 0 || root(p) !== p) {
                return;
            }
            if (size2[p] >= avg * 0.4) {
                return;
            }
            let bestN = -1;
            let bestSize = Infinity;
            m.nbs[p].forEach(function (q) {
                const r = root(q);
                if (r !== p && size2[r] < bestSize) {
                    bestSize = size2[r];
                    bestN = r;
                }
            });
            if (bestN >= 0) {
                remap[p] = bestN;
                size2[bestN] += size2[p];
                size2[p] = 0;
            } else if (size2[p] < avg * 0.15) {
                remap[p] = -1;
            }
        });

        // Новые номера по порядку
        const newId = new Int32Array(count).fill(-1);
        let next = 0;
        for (let i = 0; i < count; i++) {
            if (remap[i] === i && m.cells[i] > 0) {
                newId[i] = next++;
            }
        }
        for (let i = 0; i < N; i++) {
            const p = provOf[i];
            if (p < 0) {
                continue;
            }
            let r = p;
            while (r >= 0 && remap[r] !== r) {
                r = remap[r];
            }
            if (r < 0 || newId[r] < 0) {
                provOf[i] = -1;
                land[i] = 0;
                seaOf[i] = -1;
            } else {
                provOf[i] = newId[r];
            }
        }
        fillSea();
        count = next;
        m = measure(count);

        // Списки клеток каждой провинции (нужны для подсветки)
        const offsets = new Int32Array(count + 1);
        for (let p = 0; p < count; p++) {
            offsets[p + 1] = offsets[p] + m.cells[p];
        }
        const cellList = new Int32Array(offsets[count]);
        const fillPos = offsets.slice(0, count);
        const sumX = new Float64Array(count);
        const sumY = new Float64Array(count);
        const sumE = new Float64Array(count);
        for (let i = 0; i < N; i++) {
            const p = provOf[i];
            if (p >= 0) {
                cellList[fillPos[p]++] = i;
                sumX[p] += i % W;
                sumY[p] += Math.floor(i / W);
                sumE[p] += elev[i];
            }
        }

        // Моря, берега и соседство морей
        const seaCount = seaSeeds.length;
        const seaCoast = [];
        const seaNb = [];
        const seaSumX = new Float64Array(seaCount);
        const seaSumY = new Float64Array(seaCount);
        const seaCells = new Int32Array(seaCount);
        for (let i = 0; i < seaCount; i++) {
            seaCoast.push(new Set());
            seaNb.push(new Set());
        }
        const provSea = [];
        for (let i = 0; i < count; i++) {
            provSea.push(new Set());
        }
        for (let y = 0; y < H; y++) {
            for (let x = 0; x < W; x++) {
                const i = y * W + x;
                const z = seaOf[i];
                if (z >= 0) {
                    seaSumX[z] += x;
                    seaSumY[z] += y;
                    seaCells[z]++;
                }
                const right = x + 1 < W ? i + 1 : -1;
                const down = y + 1 < H ? i + W : -1;
                [right, down].forEach(function (q) {
                    if (q < 0) {
                        return;
                    }
                    const a = provOf[i];
                    const b = provOf[q];
                    const za = seaOf[i];
                    const zb = seaOf[q];
                    if (a >= 0 && zb >= 0) {
                        provSea[a].add(zb);
                        seaCoast[zb].add(a);
                    } else if (b >= 0 && za >= 0) {
                        provSea[b].add(za);
                        seaCoast[za].add(b);
                    } else if (za >= 0 && zb >= 0 && za !== zb) {
                        seaNb[za].add(zb);
                        seaNb[zb].add(za);
                    }
                });
            }
        }

        // Морские пути между берегами: через одно море или два соседних.
        // Море не дорога: высадка с кораблей слабее и стоит денег
        const seaLinks = [];
        for (let i = 0; i < count; i++) {
            seaLinks.push(new Map());
        }
        function link(a, b, cost) {
            if (a === b || m.nbs[a].has(b)) {
                return;
            }
            const old = seaLinks[a].get(b);
            if (old === undefined || cost < old) {
                seaLinks[a].set(b, cost);
                seaLinks[b].set(a, cost);
            }
        }
        for (let z = 0; z < seaCount; z++) {
            const coast = Array.from(seaCoast[z]);
            for (let i = 0; i < coast.length; i++) {
                for (let j = i + 1; j < coast.length; j++) {
                    link(coast[i], coast[j], 1);
                }
            }
            seaNb[z].forEach(function (z2) {
                if (z2 < z) {
                    return;
                }
                seaCoast[z].forEach(function (a) {
                    seaCoast[z2].forEach(function (b) {
                        link(a, b, 2);
                    });
                });
            });
        }

        // Оставляем только несколько ближайших путей из каждой провинции,
        // без коротких прыжков вдоль своего берега (туда проще дойти по суше)
        const keep = [];
        for (let p = 0; p < count; p++) {
            const near2 = new Set();
            m.nbs[p].forEach(function (q) {
                near2.add(q);
                m.nbs[q].forEach(function (r) {
                    near2.add(r);
                });
            });
            const px = sumX[p] / m.cells[p];
            const py = sumY[p] / m.cells[p];
            const cand = Array.from(seaLinks[p].keys())
                .filter(function (q) { return !near2.has(q); })
                .map(function (q) {
                    return { q: q, d: Math.hypot(sumX[q] / m.cells[q] - px, sumY[q] / m.cells[q] - py) };
                })
                .sort(function (a, b) { return a.d - b.d; })
                .slice(0, 4);
            keep.push(new Set(cand.map(function (c) { return c.q; })));
        }
        for (let p = 0; p < count; p++) {
            Array.from(seaLinks[p].keys()).forEach(function (q) {
                if (!keep[p].has(q) && !keep[q].has(p)) {
                    seaLinks[p].delete(q);
                }
            });
        }

        // Рельеф провинций
        const avgE = [];
        for (let p = 0; p < count; p++) {
            avgE.push({ p: p, e: sumE[p] / m.cells[p] });
        }
        avgE.sort(function (a, b) { return b.e - a.e; });
        const terrain = new Array(count);
        avgE.forEach(function (it, rank) {
            const q = rank / count;
            if (q < 0.1) {
                terrain[it.p] = "mountains";
            } else if (q < 0.27) {
                terrain[it.p] = "hills";
            } else {
                terrain[it.p] = null;
            }
        });
        const nameGen = makeNameGen(rng);
        const provinces = [];
        for (let p = 0; p < count; p++) {
            let t = terrain[p];
            if (!t) {
                const n = fbm(sumX[p] / m.cells[p] * scale * 3 + 40, sumY[p] / m.cells[p] * scale * 3 + 40);
                t = n > 0.56 ? "forest" : "plains";
            }
            const cx = sumX[p] / m.cells[p];
            const cy = sumY[p] / m.cells[p];
            // Точка для подписи: клетка провинции ближе всего к центру
            let lx = cx;
            let ly = cy;
            const ci = Math.round(cy) * W + Math.round(cx);
            if (provOf[ci] !== p) {
                let bestD = Infinity;
                for (let j = offsets[p]; j < offsets[p + 1]; j++) {
                    const c = cellList[j];
                    const dx = c % W - cx;
                    const dy = Math.floor(c / W) - cy;
                    const dd = dx * dx + dy * dy;
                    if (dd < bestD) {
                        bestD = dd;
                        lx = c % W;
                        ly = Math.floor(c / W);
                    }
                }
            }
            const dev = Math.max(1, Math.min(5, TERRAIN[t].dev + (rng() < 0.3 ? 1 : 0) - (rng() < 0.2 ? 1 : 0)));
            provinces.push({
                id: p,
                name: nameGen(),
                terrain: t,
                cells: m.cells[p],
                x: Math.round(lx),
                y: Math.round(ly),
                nb: Array.from(m.nbs[p]),
                sea: Array.from(provSea[p]),
                coastal: provSea[p].size > 0,
                links: Array.from(seaLinks[p].entries()).map(function (e) { return { to: e[0], cost: e[1] }; }),
                dev: dev,
                fort: 0,
                owner: -1,
                army: 0,
                ready: 0
            });
        }

        const seaKinds = ["Море", "Море", "Залив", "Пролив", "Море"];
        const seas = [];
        for (let z = 0; z < seaCount; z++) {
            seas.push({
                id: z,
                name: pick(rng, seaKinds) + " " + nameGen(),
                x: seaCells[z] ? Math.round(seaSumX[z] / seaCells[z]) : 0,
                y: seaCells[z] ? Math.round(seaSumY[z] / seaCells[z]) : 0,
                coast: Array.from(seaCoast[z])
            });
        }


        // Каждая область делится на 5–11 мелких провинций: город (центр области),
        // посёлки и деревни. По ним ходят войска
        const srng = makeRng((seed * 31 + 7) >>> 0);
        const subOf = new Int32Array(N).fill(-1);
        const subs = [];
        for (let p = 0; p < count; p++) {
            const pr = provinces[p];
            const n0 = offsets[p];
            const nCells = offsets[p + 1] - n0;
            const want = 5 + Math.floor(srng() * 7);
            const k = Math.max(1, Math.min(want, Math.floor(nCells / 30)));
            const seeds = [{ x: pr.x, y: pr.y }];
            while (seeds.length < k) {
                let best = null;
                let bestD = -1;
                for (let t = 0; t < 10; t++) {
                    const c = cellList[n0 + Math.floor(srng() * nCells)];
                    const cx = c % W;
                    const cy = Math.floor(c / W);
                    let dmin = Infinity;
                    seeds.forEach(function (sd) {
                        dmin = Math.min(dmin, (sd.x - cx) * (sd.x - cx) + (sd.y - cy) * (sd.y - cy));
                    });
                    if (dmin > bestD) {
                        bestD = dmin;
                        best = { x: cx, y: cy };
                    }
                }
                seeds.push(best);
            }
            const base = subs.length;
            pr.city = base;
            pr.subs = [];
            seeds.forEach(function (sd, i) {
                const kind = i === 0 ? "city" : (srng() < 0.35 ? "town" : "village");
                subs.push({ id: base + i, region: p, x: sd.x, y: sd.y, cells: 0, kind: kind, name: i === 0 ? pr.name : null, nb: new Set(), links: [], coastal: false, occ: -1 });
                pr.subs.push(base + i);
            });
            for (let j = n0; j < offsets[p + 1]; j++) {
                const c = cellList[j];
                const cx = c % W;
                const cy = Math.floor(c / W);
                let bi = 0;
                let bd = Infinity;
                for (let i = 0; i < seeds.length; i++) {
                    const d = (seeds[i].x - cx) * (seeds[i].x - cx) + (seeds[i].y - cy) * (seeds[i].y - cy);
                    if (d < bd) {
                        bd = d;
                        bi = i;
                    }
                }
                subOf[c] = base + bi;
                subs[base + bi].cells++;
            }
        }
        const subNameGen = makeNameGen(srng);
        subs.forEach(function (sb) {
            if (!sb.name) {
                sb.name = subNameGen();
            }
        });
        // Соседство мелких провинций и выход к морю
        for (let y = 0; y < H; y++) {
            for (let x = 0; x < W; x++) {
                const i = y * W + x;
                const a = subOf[i];
                if (a < 0) {
                    continue;
                }
                const r = x + 1 < W ? subOf[i + 1] : -2;
                const d = y + 1 < H ? subOf[i + W] : -2;
                if (r >= 0 && r !== a) {
                    subs[a].nb.add(r);
                    subs[r].nb.add(a);
                } else if (r === -1) {
                    subs[a].coastal = true;
                }
                if (d >= 0 && d !== a) {
                    subs[a].nb.add(d);
                    subs[d].nb.add(a);
                } else if (d === -1) {
                    subs[a].coastal = true;
                }
                if ((x > 0 && subOf[i - 1] === -1) || (y > 0 && subOf[i - W] === -1)) {
                    subs[a].coastal = true;
                }
            }
        }
        subs.forEach(function (sb) {
            sb.nb = Array.from(sb.nb);
        });
        // Морские пути между ближайшими берегами двух областей
        provinces.forEach(function (pr) {
            pr.links.forEach(function (l) {
                if (l.to < pr.id) {
                    return;
                }
                const A = provinces[l.to];
                let best = null;
                pr.subs.forEach(function (sa) {
                    if (!subs[sa].coastal) {
                        return;
                    }
                    A.subs.forEach(function (sb) {
                        if (!subs[sb].coastal) {
                            return;
                        }
                        const dd = Math.hypot(subs[sa].x - subs[sb].x, subs[sa].y - subs[sb].y);
                        if (!best || dd < best.d) {
                            best = { a: sa, b: sb, d: dd };
                        }
                    });
                });
                if (!best) {
                    best = { a: pr.city, b: A.city };
                }
                subs[best.a].links.push({ to: best.b, cost: l.cost });
                subs[best.b].links.push({ to: best.a, cost: l.cost });
            });
        });
        // Клетки каждой мелкой провинции и её границы на карте
        const subOffsets = new Int32Array(subs.length + 1);
        subs.forEach(function (sb, i) {
            subOffsets[i + 1] = subOffsets[i] + sb.cells;
        });
        const subCells = new Int32Array(subOffsets[subs.length]);
        const subPos = subOffsets.slice(0, subs.length);
        subs.forEach(function (sb) {
            sb.bx0 = W;
            sb.by0 = H;
            sb.bx1 = 0;
            sb.by1 = 0;
        });
        for (let i = 0; i < N; i++) {
            const a = subOf[i];
            if (a >= 0) {
                subCells[subPos[a]++] = i;
                const sb = subs[a];
                const x = i % W;
                const y = (i - x) / W;
                if (x < sb.bx0) {
                    sb.bx0 = x;
                }
                if (x > sb.bx1) {
                    sb.bx1 = x;
                }
                if (y < sb.by0) {
                    sb.by0 = y;
                }
                if (y > sb.by1) {
                    sb.by1 = y;
                }
            }
        }

        return {
            W: W,
            H: H,
            thr: thr,
            elev: elev,
            land: land,
            provOf: provOf,
            seaOf: seaOf,
            offsets: offsets,
            cellList: cellList,
            provinces: provinces,
            seas: seas,
            subs: subs,
            subOf: subOf,
            subOffsets: subOffsets,
            subCells: subCells,
            rng: rng,
            nameGen: nameGen
        };
    }

    function hslToHex(h, s, l) {
        s /= 100;
        l /= 100;
        const k = function (n) { return (n + h / 30) % 12; };
        const a = s * Math.min(l, 1 - l);
        const f = function (n) {
            return l - a * Math.max(-1, Math.min(k(n) - 3, Math.min(9 - k(n), 1)));
        };
        const toHex = function (x) {
            return Math.round(x * 255).toString(16).padStart(2, "0");
        };
        return "#" + toHex(f(0)) + toHex(f(8)) + toHex(f(4));
    }

    function nationTitle(gov, base) {
        return GOVS[gov].title + " " + base;
    }

    function makeNation(G, id, base, gov, rng) {
        const hue = (id * 137.508 + (G.seed % 360)) % 360;
        return {
            id: id,
            base: base,
            name: nationTitle(gov, base),
            gov: gov,
            color: hslToHex(hue, 55 + (id % 3) * 10, 46 + (id % 2) * 8),
            alive: true,
            capital: -1,
            gold: 40,
            manpower: 20,
            stability: 60,
            focus: "trade",
            focusTurn: -10,
            aggr: 0.2 + rng() * 0.7,
            caution: 0.2 + rng() * 0.7,
            isPlayer: false,
            ruler: null,
            food: 80,
            crisis: 0,
            mood: 20
        };
    }

    // Новая игра: мир, страны, отношения
    function createGame(seed, sizeKey, startYear) {
        const geo = generateGeography(seed, sizeKey, 3);
        const size = SIZES[sizeKey] || SIZES.medium;
        const rng = geo.rng;
        const G = {
            version: 1,
            geoVer: 3,
            seed: seed,
            size: sizeKey,
            geo: geo,
            provinces: geo.provinces,
            seas: geo.seas,
            nations: [],
            rel: {},
            wars: {},
            allies: {},
            naps: {},
            truces: {},
            turn: 0,
            startYear: startYear || 1000,
            year: startYear || 1000,
            player: -1,
            log: [],
            pending: [],
            ended: null,
            century: false,
            worldCrisis: 0,
            month: 0,
            day: 0,
            armies: [],
            fleets: [],
            nextFleet: 0,
            nextArmy: 1,
            generals: [],
            nextGen: 0,
            trades: {},
            sandbox: false,
            events: []
        };
        const P = G.provinces;

        // Участки суши (материки и острова)
        const comp = new Int32Array(P.length).fill(-1);
        const compSize = [];
        P.forEach(function (p) {
            if (comp[p.id] >= 0) {
                return;
            }
            const c = compSize.length;
            let n = 0;
            const stack = [p.id];
            comp[p.id] = c;
            while (stack.length) {
                const q = stack.pop();
                n++;
                P[q].nb.forEach(function (r) {
                    if (comp[r] < 0) {
                        comp[r] = c;
                        stack.push(r);
                    }
                });
            }
            compSize.push(n);
        });

        // Столицы подальше друг от друга, на больших материках
        const candidates = P.filter(function (p) { return compSize[comp[p.id]] >= 5; });
        const caps = [];
        const nCount = Math.min(size.nations, Math.max(3, Math.floor(candidates.length / 4)));
        if (candidates.length) {
            caps.push(candidates[Math.floor(rng() * candidates.length)].id);
        }
        while (caps.length < nCount && caps.length < candidates.length) {
            let best = -1;
            let bestD = -1;
            candidates.forEach(function (p) {
                if (caps.indexOf(p.id) >= 0) {
                    return;
                }
                let dmin = Infinity;
                caps.forEach(function (c) {
                    const dx = P[c].x - p.x;
                    const dy = P[c].y - p.y;
                    dmin = Math.min(dmin, dx * dx + dy * dy);
                });
                dmin *= 0.75 + rng() * 0.5;
                if (dmin > bestD) {
                    bestD = dmin;
                    best = p.id;
                }
            });
            caps.push(best);
        }

        const govKeys = Object.keys(GOVS);
        caps.forEach(function (c, i) {
            const gov = govKeys[Math.floor(rng() * govKeys.length)];
            const n = makeNation(G, i, geo.nameGen(), gov, rng);
            n.ruler = makeRuler(G, n, rng);
            n.capital = c;
            G.nations.push(n);
            P[c].owner = i;
        });

        // Страны растут от столиц, часть земель остаётся вольной
        const targets = G.nations.map(function () { return 3 + Math.floor(rng() * 6); });
        let grew = true;
        while (grew) {
            grew = false;
            G.nations.forEach(function (n, i) {
                const own = P.filter(function (p) { return p.owner === i; });
                if (own.length >= targets[i]) {
                    return;
                }
                const frontier = [];
                own.forEach(function (p) {
                    p.nb.forEach(function (q) {
                        if (P[q].owner === -1) {
                            frontier.push(q);
                        }
                    });
                });
                if (frontier.length) {
                    P[frontier[Math.floor(rng() * frontier.length)]].owner = i;
                    grew = true;
                }
            });
        }

        P.forEach(function (p) {
            if (p.owner >= 0) {
                p.army = 2 + p.dev;
                if (G.nations[p.owner].capital === p.id) {
                    p.army += 6;
                    p.dev = Math.min(6, p.dev + 1);
                    p.fort = 1;
                }
            } else {
                p.army = 1 + p.dev;
            }
            p.ready = p.army;
            p.mix = cloneMix(GOV_MIX[p.owner >= 0 ? G.nations[p.owner].gov : "free"]);
            p.farm = 0;
            p.pop = Math.round((p.dev * 1800 + p.subs.length * 350) * (0.8 + rng() * 0.4));
        });
        assignResources(G);

        // Отношения: соседи настороженнее, одна вера — дружнее
        G.nations.forEach(function (a) {
            G.nations.forEach(function (b) {
                if (a.id >= b.id) {
                    return;
                }
                let r = Math.round(-15 + rng() * 45);
                if (areNeighbors(G, a.id, b.id)) {
                    r -= 10;
                }
                if (a.gov === b.gov) {
                    r += a.gov === "theocracy" ? 20 : 8;
                }
                setRel(G, a.id, b.id, r);
            });
        });

        // Запас провизии почти на год
        G.nations.forEach(function (n) {
            n.food = Math.round(economy(G, n.id).eat * 0.9);
        });

        addLog(G, "Начинается " + romanCentury(G.year) + " век. На карте " + G.nations.length + " держав.", "info");
        // У каждой страны есть один полководец 0 уровня, у городов стража
        G.nations.forEach(function (n) {
            newGeneral(G, n.id, 0);
        });
        P.forEach(function (p) {
            p.guard = p.owner >= 0 ? guardCap(G, p) : 1;
        });
        return G;
    }

    function romanCentury(year) {
        const c = Math.floor(year / 100) + 1;
        const romans = [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]];
        let n = c;
        let out = "";
        romans.forEach(function (r) {
            while (n >= r[0]) {
                out += r[1];
                n -= r[0];
            }
        });
        return out;
    }

    /* =====================================================
       СОХРАНЕНИЕ
       ===================================================== */

    // Ресурсы раскладываются по зерну мира, поэтому их не нужно хранить
    function assignResources(G) {
        const r = makeRng((G.seed ^ 0x5bd1e995) >>> 0);
        G.provinces.forEach(function (p) {
            // Ресурс зависит от местности: в горах руда и камень, в лесах лес и меха,
            // на равнинах лошади, вино, соль и редкие шёлк с пряностями, у моря рыба
            p.res = null;
            const x = r();
            const roll = function (table) {
                let sum = 0;
                table.forEach(function (t) { sum += t[1]; });
                let v = r() * sum;
                for (let i = 0; i < table.length; i++) {
                    v -= table[i][1];
                    if (v <= 0) {
                        return table[i][0];
                    }
                }
                return table[table.length - 1][0];
            };
            if (x < 0.68) {
                let table;
                if (p.terrain === "mountains") {
                    table = [["iron", 5], ["stone", 4], ["silver", 3], ["gold", 2], ["diamond", 1.2]];
                } else if (p.terrain === "hills") {
                    table = [["iron", 5], ["stone", 4], ["silver", 2], ["gold", 1.5], ["wine", 2], ["horses", 1.5], ["diamond", 0.5]];
                } else if (p.terrain === "forest") {
                    table = [["wood", 6], ["furs", 4], ["iron", 1.5], ["horses", 1]];
                } else {
                    table = [["horses", 5], ["wine", 3], ["salt", 2.5], ["wood", 1.5], ["stone", 1], ["spices", 1], ["silk", 0.8]];
                }
                if (p.coastal) {
                    table = table.concat([["fish", 4], ["salt", 1.5]]);
                }
                p.res = roll(table);
            }
            if (p.mine === undefined) {
                p.mine = 0;
            }
            if (p.build === undefined) {
                p.build = null;
            }
        });
    }

    function serialize(G) {
        return JSON.stringify({
            version: 3,
            geoVer: G.geoVer || 1,
            seed: G.seed,
            size: G.size,
            provinces: G.provinces.map(function (p) {
                const b = p.build;
                return [p.owner, p.army, p.dev, p.fort, p.mine, b ? b.t : 0, b ? b.left : 0, b ? b.total : 0,
                    p.farm, Math.round(p.pop), TROOP_KEYS.map(function (k) { return Math.round((p.mix[k] || 0) * 1000) / 1000; }),
                    p.tport || 0, p.wport || 0, p.tships || 0, p.guard || 0];
            }),
            occ: G.geo.subs.filter(function (sb) { return sb.occ >= 0; }).map(function (sb) { return [sb.id, sb.occ]; }),
            worldCrisis: G.worldCrisis,
            nations: G.nations,
            rel: G.rel,
            wars: G.wars,
            allies: G.allies,
            naps: G.naps,
            truces: G.truces,
            turn: G.turn,
            startYear: G.startYear,
            year: G.year,
            month: G.month,
            day: G.day,
            hour: G.hour || 0,
            armies: G.armies,
            nextArmy: G.nextArmy,
            fleets: G.fleets || [],
            nextFleet: G.nextFleet || 0,
            generals: G.generals || [],
            nextGen: G.nextGen || 0,
            trades: G.trades || {},
            sandbox: G.sandbox,
            player: G.player,
            log: G.log.slice(-200),
            logTotal: G.logTotal || G.log.length,
            pending: G.pending,
            ended: G.ended,
            century: G.century,
            known: G.known || null,
            spies: G.spies || {},
            spyOps: G.spyOps || []
        });
    }

    function deserialize(text) {
        const s = JSON.parse(text);
        if (!s || [1, 2, 3].indexOf(s.version) < 0) {
            throw new Error("save");
        }
        const geoVer = s.geoVer || 1;
        const geo = generateGeography(s.seed, s.size, geoVer);
        const G = {
            version: 3,
            geoVer: geoVer,
            seed: s.seed,
            size: s.size,
            geo: geo,
            provinces: geo.provinces,
            seas: geo.seas,
            nations: s.nations,
            rel: s.rel,
            wars: s.wars,
            allies: s.allies,
            naps: s.naps,
            truces: s.truces,
            turn: s.turn,
            startYear: s.startYear,
            year: s.year,
            month: s.month || 0,
            day: s.day || 0,
            hour: s.hour || 0,
            armies: s.version === 3 ? (s.armies || []) : [],
            worldCrisis: s.worldCrisis || 0,
            nextArmy: s.nextArmy || 1,
            fleets: Array.isArray(s.fleets) ? s.fleets : [],
            nextFleet: s.nextFleet || 0,
            generals: Array.isArray(s.generals) ? s.generals : [],
            nextGen: s.nextGen || 0,
            trades: s.trades && typeof s.trades === "object" ? s.trades : {},
            sandbox: Boolean(s.sandbox),
            player: s.player,
            log: s.log || [],
            logTotal: s.logTotal || (s.log || []).length,
            pending: s.pending || [],
            ended: s.ended || null,
            century: Boolean(s.century),
            known: Array.isArray(s.known) && s.known.length === geo.provinces.length ? s.known : null,
            spies: s.spies && typeof s.spies === "object" ? s.spies : {},
            spyOps: Array.isArray(s.spyOps) ? s.spyOps : [],
            events: []
        };
        if (s.provinces.length !== G.provinces.length) {
            throw new Error("save");
        }
        s.provinces.forEach(function (d, i) {
            const p = G.provinces[i];
            p.owner = d[0];
            p.army = d[1];
            if (s.version === 1) {
                p.dev = d[3];
                p.fort = d[4];
                p.mine = 0;
                p.build = null;
            } else {
                p.dev = d[2];
                p.fort = d[3];
                p.mine = d[4];
                p.build = d[5] ? { t: d[5], left: d[6], total: d[7] } : null;
            }
            p.ready = p.army;
            p.tport = d[11] || 0;
            p.wport = d[12] || 0;
            p.tships = d[13] || 0;
            p.guard = d[14] === undefined ? 2 : d[14];
            if (s.version === 3) {
                p.farm = d[8] || 0;
                p.pop = d[9] || 0;
                p.mix = cloneMix(null);
                TROOP_KEYS.forEach(function (k, i) {
                    p.mix[k] = d[10] ? d[10][i] || 0 : 0;
                });
            } else {
                p.farm = 0;
                p.pop = p.dev * 1800 + p.subs.length * 350;
                p.mix = cloneMix(GOV_MIX[p.owner >= 0 && s.nations[p.owner] ? s.nations[p.owner].gov : "free"]);
            }
        });
        (s.occ || []).forEach(function (o) {
            if (G.geo.subs[o[0]]) {
                G.geo.subs[o[0]].occ = o[1];
            }
        });
        // Старые сохранения: войска в пути возвращаются в столицы
        if (s.version !== 3) {
            (s.armies || []).forEach(function (a) {
                const n = G.nations[a.owner];
                if (n && n.alive && n.capital >= 0) {
                    G.provinces[n.capital].army += a.units;
                }
            });
        }
        G.nations.forEach(function (n) {
            if (n.food === undefined) {
                n.food = 80;
            }
            if (n.crisis === undefined) {
                n.crisis = 0;
            }
        });
        assignResources(G);
        G.nations.forEach(function (n) {
            if (!n.ruler) {
                n.ruler = makeRuler(G, n, Math.random);
            }
        });
        return G;
    }

    /* =====================================================
       ОТНОШЕНИЯ И ДОГОВОРЫ
       ===================================================== */

    function key(a, b) {
        return a < b ? a + "|" + b : b + "|" + a;
    }

    function getRel(G, a, b) {
        if (a === b) {
            return 100;
        }
        const v = G.rel[key(a, b)];
        return v === undefined ? 0 : v;
    }

    function setRel(G, a, b, v) {
        G.rel[key(a, b)] = Math.max(-100, Math.min(100, Math.round(v)));
    }

    function addRel(G, a, b, d) {
        setRel(G, a, b, getRel(G, a, b) + d);
    }

    function atWar(G, a, b) {
        return Boolean(G.wars[key(a, b)]);
    }

    function allied(G, a, b) {
        return Boolean(G.allies[key(a, b)]);
    }

    function napUntil(G, a, b) {
        return G.naps[key(a, b)] || 0;
    }

    function truceUntil(G, a, b) {
        return G.truces[key(a, b)] || 0;
    }

    function enemiesOf(G, a) {
        return G.nations.filter(function (n) { return n.alive && n.id !== a && atWar(G, a, n.id); });
    }

    function alliesOf(G, a) {
        return G.nations.filter(function (n) { return n.alive && n.id !== a && allied(G, a, n.id); });
    }

    function ownedBy(G, id) {
        return G.provinces.filter(function (p) { return p.owner === id; });
    }

    function strength(G, id) {
        let s = 0;
        G.provinces.forEach(function (p) {
            if (p.owner === id) {
                s += p.army;
            }
        });
        (G.armies || []).forEach(function (a) {
            if (a.owner === id) {
                s += a.units;
            }
        });
        return s;
    }

    function minesOf(G, id) {
        const m = { income: 0 };
        RES_KEYS.forEach(function (k) {
            m[k] = 0;
        });
        G.provinces.forEach(function (p) {
            if (p.owner === id && p.mine && p.res) {
                m[p.res]++;
                m.income += RESOURCES[p.res].income;
            }
        });
        return m;
    }

    // Какими ресурсами страна пользуется: свои добытые и полученные по торговле (если путь не перерезан)
    function resAccess(G, id) {
        const k = G.year * 400 + G.month * 31 + G.day;
        G._res = G._res || {};
        const c = G._res[id];
        if (c && c.key === k) {
            return c.v;
        }
        const own = minesOf(G, id);
        const v = { own: {}, imported: {}, has: {} };
        RES_KEYS.forEach(function (r) {
            if (own[r] > 0) {
                v.own[r] = own[r];
                v.has[r] = true;
            }
        });
        tradePartners(G, id).forEach(function (m) {
            if (routeCut(G, id, m.id)) {
                return;
            }
            const theirs = minesOf(G, m.id);
            RES_KEYS.forEach(function (r) {
                if (theirs[r] > 0 && !v.own[r]) {
                    v.imported[r] = m.id;
                    v.has[r] = true;
                }
            });
        });
        G._res[id] = { key: k, v: v };
        return v;
    }

    function hasRes(G, id, r) {
        return id >= 0 && Boolean(resAccess(G, id).has[r]);
    }

    // Итоговая цена стройки с учётом камня и леса
    function buildCost(G, id, pid, type) {
        const p = G.provinces[pid];
        let c;
        if (type === "develop") {
            c = developCost(G, id, p);
        } else if (type === "fort") {
            c = fortCost(p);
        } else if (type === "mine") {
            c = mineCost(p);
        } else if (type === "farm") {
            c = farmCost(p);
        } else {
            c = PORT_COST[type] || 0;
        }
        if ((type === "develop" || type === "fort") && hasRes(G, id, "stone")) {
            c *= 0.75;
        }
        if (type === "tport" || type === "wport") {
            c *= hasRes(G, id, "wood") ? 0.75 : 1.25;
        }
        return Math.round(c);
    }

    function wshipCost(G, id) {
        return hasRes(G, id, "wood") ? WSHIP_COST : Math.round(WSHIP_COST * 1.4);
    }

    // Железо и полководец делают войско сильнее
    function armyBonus(G, id) {
        if (id < 0) {
            return 1;
        }
        const n = G.nations[id];
        let b = 1 + 0.06 * Math.min(5, minesOf(G, id).iron);
        if (n && n.ruler && n.ruler.trait === "commander") {
            b *= 1.1;
        }
        b *= 1 + 0.05 * wealthOf(G, id);
        return b;
    }

    function areNeighbors(G, a, b) {
        return G.provinces.some(function (p) {
            if (p.owner !== a) {
                return false;
            }
            return p.nb.some(function (q) { return G.provinces[q].owner === b; }) ||
                p.links.some(function (l) { return G.provinces[l.to].owner === b; });
        });
    }

    function addLog(G, text, kind, about) {
        G.logTotal = (G.logTotal || G.log.length) + 1;
        G.log.push({ year: G.year, month: G.month, text: text, kind: kind || "info", about: about || [] });
        if (G.log.length > 400) {
            G.log.splice(0, G.log.length - 400);
        }
    }

    function involvesPlayer(G, ids) {
        return ids.indexOf(G.player) >= 0;
    }

    /* =====================================================
       ЭКОНОМИКА
       ===================================================== */

    function sumDev(G, id) {
        let s = 0;
        G.provinces.forEach(function (p) {
            if (p.owner === id) {
                s += p.dev;
            }
        });
        return s;
    }

    // Доля деревень и посёлков области, занятых врагом
    function occFrac(G, p) {
        let k = 0;
        p.subs.forEach(function (sid) {
            if (G.geo.subs[sid].occ >= 0) {
                k++;
            }
        });
        return k / p.subs.length;
    }

    // Богатая казна: войско сильнее, стройки быстрее (0..2)
    // Слабая экономика: мало денег в казне или почти нет дохода
    function isWeak(G, id) {
        const n = G.nations[id];
        const base = Math.max(15, sumDev(G, id) * 1.4);
        return n.gold < base * 0.6 || n.stability < 35;
    }

    function wealthOf(G, id) {
        const n = G.nations[id];
        if (!n) {
            return 0;
        }
        const base = Math.max(15, sumDev(G, id) * 1.4);
        return Math.max(0, Math.min(2, n.gold / base));
    }

    function economy(G, id) {
        const n = G.nations[id];
        const army = strength(G, id);
        let dev = 0;
        let pop = 0;
        let harvest = 0;
        let eat = 0;
        G.provinces.forEach(function (p) {
            if (p.owner !== id) {
                return;
            }
            const free = 1 - occFrac(G, p);
            dev += p.dev * free;
            pop += p.pop;
            harvest += p.pop / 1000 * 12 * 1.2 * TERRAIN[p.terrain].food * (1 + 0.3 * (p.farm || 0)) * free;
            eat += p.pop / 1000 * 12;
            if (p.mine && p.res === "fish") {
                harvest += 60 * free;
            }
        });
        eat += army * 2;
        let mult = 1;
        if (n.gov === "republic") {
            mult *= 1.15;
        }
        if (n.focus === "trade") {
            mult *= 1.2;
        }
        if (n.ruler && n.ruler.trait === "treasurer") {
            mult *= 1.1;
        }
        if (n.crisis > 0) {
            mult *= 0.75;
        }
        if (n.food <= 0 && eat > harvest) {
            mult *= 0.85;
        }
        // Мир живёт торговлей: без договоров и портов доход ниже
        const traders = tradePartners(G, id).length;
        const hasPorts = G.provinces.some(function (p) { return p.owner === id && p.tport; });
        if (!traders && !hasPorts) {
            mult *= 0.8;
        }
        // Довольство народа
        const mood = n.mood === undefined ? 20 : n.mood;
        if (mood < -50) {
            mult *= 0.8;
        } else if (mood > 50) {
            mult *= 1.1;
        }
        mult *= 0.7 + n.stability * 0.006;
        // Усталость от войны: доход падает до −40%
        const weary = n.weary || 0;
        mult *= 1 - weary * 0.004;
        const mines = minesOf(G, id);
        const trade = tradeIncome(G, id) + tradeDealIncome(G, id);
        const income = (dev * 1.4 + pop / 1000 * 0.12 + mines.income + trade) * mult;
        // На войне войско обходится дороже: походы, обозы, жалованье
        const atWarNow = enemiesOf(G, id).length > 0;
        const upkeep = army * 0.22 * (atWarNow ? 1.3 : 1);
        let mpGain = dev * 1.2 * (1 - weary * 0.005);
        if (n.gov === "tribes") {
            mpGain *= 1.3;
        }
        if (n.focus === "army") {
            mpGain *= 1.5;
        }
        return {
            dev: Math.round(dev),
            pop: Math.round(pop),
            mines: mines,
            mineIncome: Math.round(mines.income * mult * 10) / 10,
            tradeIncome: Math.round(trade * mult * 10) / 10,
            income: Math.round(income * 10) / 10,
            upkeep: Math.round(upkeep * 10) / 10,
            net: Math.round((income - upkeep) * 10) / 10,
            mpGain: Math.round(mpGain * 10) / 10,
            mpCap: Math.round(dev * 8),
            harvest: Math.round(harvest),
            eat: Math.round(eat),
            food: Math.round(harvest - eat)
        };
    }

    function recruitCost(G, id, type) {
        const n = G.nations[id];
        let c = TROOPS[type || "sword"].cost;
        if (type === "horse" && !hasRes(G, id, "horses")) {
            c *= 2;
        }
        if (n.gov === "tribes") {
            c *= 0.75;
        }
        if (n.crisis > 0) {
            c *= 1.25;
        }
        return Math.round(c * 100) / 100;
    }

    function developCost(G, id, p) {
        let c = 15 + 15 * p.dev;
        if (G.nations[id].focus === "growth") {
            c = Math.round(c * 0.7);
        }
        return c;
    }

    function fortCost(p) {
        return 25 * (p.fort + 1);
    }

    // Набор войска: до count отрядов выбранного рода в своей области
    function recruit(G, id, pid, count, type) {
        const n = G.nations[id];
        const p = G.provinces[pid];
        const t = TROOPS[type] ? type : "sword";
        if (p.owner !== id) {
            return { ok: false, why: "Это не ваша провинция." };
        }
        if (TROOPS[t].iron && !hasRes(G, id, "iron")) {
            return { ok: false, why: "Для арбалетчиков нужно железо: свой рудник или торговый договор со страной, где его добывают." };
        }
        const cost = recruitCost(G, id, t);
        const total = strength(G, id);
        const room = MAX_UNITS - total;
        if (room <= 0) {
            return { ok: false, why: "Войско уже миллион воинов — больше не собрать." };
        }
        const k = Math.min(count, room, Math.floor(n.gold / cost), Math.floor(n.manpower));
        if (k <= 0) {
            return { ok: false, why: n.gold < cost ? "Не хватает монет." : "Не хватает людей для войска: подождите, пока подрастут новобранцы." };
        }
        n.gold -= k * cost;
        n.manpower -= k;
        p.mix = blendMix(p.mix, p.army, oneTroop(t), k);
        p.army += k;
        return { ok: true, count: k, cost: k * cost, type: t };
    }

    function mineCost(p) {
        return p.res ? RESOURCES[p.res].cost : 0;
    }

    function farmCost(p) {
        return 20 + 15 * (p.farm || 0);
    }

    function buildDays(G, id, type) {
        const n = G.nations[id];
        let d = BUILDS[type].days;
        if (n && n.ruler && n.ruler.trait === "builder") {
            d = Math.round(d * 0.75);
        }
        d = Math.round(d * (1 - 0.12 * wealthOf(G, id)));
        if (hasRes(G, id, "wood")) {
            d = Math.round(d * 0.8);
        }
        if ((type === "develop" || type === "fort") && hasRes(G, id, "stone")) {
            d = Math.round(d * 0.85);
        }
        return d;
    }

    // Начать стройку: деньги сразу, готово через несколько месяцев
    function startBuild(G, id, pid, type) {
        const n = G.nations[id];
        const p = G.provinces[pid];
        if (p.owner !== id) {
            return { ok: false, why: "Это не ваша провинция." };
        }
        if (p.build) {
            return { ok: false, why: "Здесь уже идёт стройка." };
        }
        let cost;
        if (type === "develop") {
            if (p.dev >= 6) {
                return { ok: false, why: "Город уже самый большой." };
            }
            cost = developCost(G, id, p);
        } else if (type === "fort") {
            if (p.fort >= 3) {
                return { ok: false, why: "Стены уже самые крепкие." };
            }
            cost = fortCost(p);
        } else if (type === "mine") {
            if (!p.res) {
                return { ok: false, why: "Здесь нет ресурсов." };
            }
            if (p.mine) {
                return { ok: false, why: "Рудник уже есть." };
            }
            cost = mineCost(p);
        } else if (type === "farm") {
            if ((p.farm || 0) >= 3) {
                return { ok: false, why: "Здесь уже три фермы." };
            }
            cost = farmCost(p);
        } else if (type === "tport" || type === "wport") {
            if (!p.coastal) {
                return { ok: false, why: "Порт строят только на берегу моря." };
            }
            if (p[type]) {
                return { ok: false, why: "Такой порт здесь уже есть." };
            }
            cost = PORT_COST[type];
        } else {
            return { ok: false, why: "Нельзя." };
        }
        cost = buildCost(G, id, pid, type);
        if (n.gold < cost) {
            return { ok: false, why: "Не хватает монет: нужно " + money(cost) + "." };
        }
        n.gold -= cost;
        const days = buildDays(G, id, type);
        p.build = { t: type, left: days, total: days };
        return { ok: true, cost: cost, days: days };
    }

    function finishBuild(G, p) {
        const b = p.build;
        p.build = null;
        if (b.t === "develop") {
            p.dev = Math.min(6, p.dev + 1);
        } else if (b.t === "fort") {
            p.fort = Math.min(3, p.fort + 1);
        } else if (b.t === "mine") {
            p.mine = 1;
        } else if (b.t === "farm") {
            p.farm = Math.min(3, (p.farm || 0) + 1);
        } else if (b.t === "tport") {
            p.tport = 1;
            p.tships = Math.max(1, p.tships || 0);
        } else if (b.t === "wport") {
            p.wport = 1;
        }
        G.events.push({ type: "built", pid: p.id, owner: p.owner, what: b.t });
    }

    function develop(G, id, pid) {
        return startBuild(G, id, pid, "develop");
    }

    function fortify(G, id, pid) {
        return startBuild(G, id, pid, "fort");
    }

    function buildMine(G, id, pid) {
        return startBuild(G, id, pid, "mine");
    }

    function buildFarm(G, id, pid) {
        return startBuild(G, id, pid, "farm");
    }

    function setFocus(G, id, focus) {
        const n = G.nations[id];
        if (!FOCUS[focus]) {
            return { ok: false, why: "Нет такого курса." };
        }
        if (G.turn - n.focusTurn < 5 && n.focus !== focus) {
            return { ok: false, why: "Курс можно менять раз в 5 лет. Следующая смена: " + (G.startYear + n.focusTurn + 5) + " год." };
        }
        if (n.focus !== focus) {
            n.focus = focus;
            n.focusTurn = G.turn;
        }
        return { ok: true };
    }

    /* =====================================================
       ПЕРЕДВИЖЕНИЕ И СРАЖЕНИЯ
       ===================================================== */

    // Защитникам помогает родная земля, рельеф и крепость
    function defenseOf(G, p) {
        const k = (1.1 + TERRAIN[p.terrain].def + p.fort * 0.25) * armyBonus(G, p.owner);
        return p.army * k * mixDef(p.mix || GOV_MIX.free) + (p.guard || 0) * k * 1.2;
    }

    // Куда можно пойти из провинции: по суше или морем
    function moveOptions(G, pid) {
        const p = G.provinces[pid];
        const id = p.owner;
        const out = [];
        p.nb.forEach(function (q) {
            out.push({ to: q, sea: false });
        });
        p.links.forEach(function (l) {
            out.push({ to: l.to, sea: true, cost: l.cost });
        });
        return out.map(function (o) {
            const t = G.provinces[o.to];
            let kind;
            if (t.owner === id) {
                kind = "move";
            } else if (t.owner === -1) {
                kind = "attack";
            } else if (atWar(G, id, t.owner)) {
                kind = "attack";
            } else if (allied(G, id, t.owner)) {
                kind = "blocked-ally";
            } else {
                kind = "blocked";
            }
            o.kind = kind;
            return o;
        });
    }

    function seaCost(units, cost) {
        return Math.max(3, Math.ceil(units * 0.5 * (cost || 1)));
    }

    // Шансы атаки: отношение силы нападающих к силе защиты
    function attackOdds(G, from, to, units, bySea) {
        const t = G.provinces[to];
        const att = units * (bySea ? 0.7 : 1);
        const def = Math.max(0.5, defenseOf(G, t));
        return att / def;
    }

    function oddsLabel(ratio) {
        if (ratio >= 1.6) {
            return { text: "Высокие", tone: "good" };
        }
        if (ratio >= 1.1) {
            return { text: "Неплохие", tone: "ok" };
        }
        if (ratio >= 0.8) {
            return { text: "Равные", tone: "warn" };
        }
        return { text: "Низкие", tone: "bad" };
    }

    function moveArmy(G, from, to, units, rnd) {
        const r = rnd || Math.random;
        const a = G.provinces[from];
        const t = G.provinces[to];
        const id = a.owner;
        const n = G.nations[id];
        units = Math.floor(units);
        if (units <= 0 || units > a.ready) {
            return { ok: false, why: "Столько готовых воинов здесь нет." };
        }
        const opt = moveOptions(G, from).filter(function (o) { return o.to === to; })[0];
        if (!opt) {
            return { ok: false, why: "Туда отсюда не дойти." };
        }
        if (opt.kind === "blocked" || opt.kind === "blocked-ally") {
            return { ok: false, why: "С этой страной нет войны. Сначала объявите войну." };
        }
        let gold = 0;
        if (opt.sea) {
            gold = seaCost(units, opt.cost);
            if (n.gold < gold) {
                return { ok: false, why: "Перевезти войско морем стоит " + money(gold) + "." };
            }
            n.gold -= gold;
        }

        a.army -= units;
        a.ready -= units;

        if (opt.kind === "move") {
            t.army += units;
            return { ok: true, kind: "move", gold: gold };
        }

        // Сражение
        const defOwner = t.owner;
        const att = units * (opt.sea ? 0.7 : 1) * (0.85 + r() * 0.3);
        const def = Math.max(0.3, defenseOf(G, t)) * (0.85 + r() * 0.3);
        const res = { ok: true, kind: "battle", gold: gold, from: from, to: to, attacker: id, defender: defOwner, units: units, defenders: t.army };
        if (att > def) {
            const lost = Math.min(units - 1, Math.round(units * (def / att) * 0.6));
            res.won = true;
            res.attLoss = lost;
            res.defLoss = t.army;
            t.army = units - lost;
            t.ready = 0;
            captureProvince(G, to, id);
        } else {
            const defLoss = Math.min(t.army, Math.round(t.army * (att / def) * 0.5));
            res.won = false;
            res.attLoss = units;
            res.defLoss = defLoss;
            t.army -= defLoss;
            if (t.ready > t.army) {
                t.ready = t.army;
            }
        }
        if (defOwner >= 0) {
            const w = G.wars[key(id, defOwner)];
            if (w) {
                w.battles = (w.battles || 0) + 1;
            }
        }
        return res;
    }

    function captureProvince(G, pid, newOwner) {
        G._routes = {};
        const p = G.provinces[pid];
        const old = p.owner;
        p.owner = newOwner;
        p.build = null;
        p.subs.forEach(function (sid) {
            G.geo.subs[sid].occ = -1;
        });
        dirtyRegion(G, pid);
        p.dev = Math.max(1, p.dev - (p.dev > 2 ? 1 : 0));
        if (p.fort > 0) {
            p.fort--;
        }
        if (old >= 0) {
            // Захваты тревожат остальные страны
            G.nations.forEach(function (m) {
                if (m.alive && m.id !== newOwner && m.id !== old && !allied(G, m.id, newOwner)) {
                    addRel(G, m.id, newOwner, -1);
                }
            });
            const w = G.wars[key(newOwner, old)];
            if (w) {
                w.taken = w.taken || {};
                w.taken[newOwner] = (w.taken[newOwner] || 0) + 1;
                w.taken[old] = (w.taken[old] || 0) - 1;
            }
            const loser = G.nations[old];
            if (loser.capital === pid) {
                loser.stability = Math.max(0, loser.stability - 12);
                const rest = ownedBy(G, old);
                if (rest.length) {
                    rest.sort(function (a, b) { return b.dev - a.dev; });
                    loser.capital = rest[0].id;
                    addLog(G, loser.name + " теряет столицу " + p.name + ". Новая столица: " + rest[0].name + ".", "war", [old, newOwner]);
                }
            }
            if (!ownedBy(G, old).length) {
                eliminate(G, old, newOwner);
            }
        }
    }

    function eliminate(G, id, by) {
        const n = G.nations[id];
        n.alive = false;
        n.capital = -1;
        G.armies = (G.armies || []).filter(function (a) { return a.owner !== id; });
        Object.keys(G.wars).forEach(function (k) {
            const parts = k.split("|").map(Number);
            if (parts[0] === id || parts[1] === id) {
                delete G.wars[k];
            }
        });
        Object.keys(G.allies).forEach(function (k) {
            const parts = k.split("|").map(Number);
            if (parts[0] === id || parts[1] === id) {
                delete G.allies[k];
            }
        });
        G.pending = G.pending.filter(function (r) { return r.from !== id && r.against !== id; });
        addLog(G, n.name + " исчезает с карты" + (by >= 0 ? ": последние земли взяла " + G.nations[by].name : "") + ".", "war", [id, by]);
        if (id === G.player) {
            G.ended = { type: "defeat" };
        }
    }

    /* =====================================================
       ДИПЛОМАТИЯ
       ===================================================== */

    function canDeclareWar(G, a, b) {
        if (a === b || !G.nations[b].alive) {
            return { ok: false, why: "Нельзя." };
        }
        if (atWar(G, a, b)) {
            return { ok: false, why: "Вы уже воюете." };
        }
        if (allied(G, a, b)) {
            return { ok: false, why: "Сначала разорвите союз." };
        }
        return { ok: true, breaksTreaty: napUntil(G, a, b) > G.turn || truceUntil(G, a, b) > G.turn };
    }

    function declareWar(G, a, b) {
        const check = canDeclareWar(G, a, b);
        if (!check.ok) {
            return check;
        }
        if (trading(G, a, b)) {
            endTrade(G, a, b, true);
        }
        const A = G.nations[a];
        const B = G.nations[b];
        if (check.breaksTreaty) {
            // Нарушить договор: позор для всех соседей
            A.stability = Math.max(0, A.stability - 15);
            G.nations.forEach(function (n) {
                if (n.alive && n.id !== a) {
                    addRel(G, a, n.id, -10);
                }
            });
            addRel(G, a, b, -30);
            delete G.naps[key(a, b)];
            delete G.truces[key(a, b)];
            addLog(G, A.name + " нарушает договор с " + B.name + ".", "dip", [a, b]);
        }

        const sideA = [a];
        const sideB = [b];
        const calls = [];

        // Союзники защищающегося вступают сами
        alliesOf(G, b).forEach(function (n) {
            if (n.id === a || allied(G, n.id, a)) {
                return;
            }
            if (n.id === G.player) {
                calls.push({ type: "call", from: b, against: a, ally: n.id, defensive: true });
            } else {
                sideB.push(n.id);
            }
        });
        // Союзники нападающего: соглашаются, если отношения хорошие
        alliesOf(G, a).forEach(function (n) {
            if (n.id === b || allied(G, n.id, b) || sideB.indexOf(n.id) >= 0) {
                return;
            }
            if (n.id === G.player) {
                calls.push({ type: "call", from: a, against: b, ally: n.id, defensive: false });
            } else if (getRel(G, a, n.id) >= 45 && Math.random() < 0.55 + n.aggr * 0.3) {
                sideA.push(n.id);
            } else {
                addRel(G, a, n.id, -15);
            }
        });

        sideA.forEach(function (x) {
            sideB.forEach(function (y) {
                startWar(G, x, y, x === a && y === b);
            });
        });
        addRel(G, a, b, -40);

        let text = A.name + " объявляет войну: " + B.name + ".";
        const joined = sideA.slice(1).concat(sideB.slice(1)).map(function (id) { return G.nations[id].name; });
        if (joined.length) {
            text += " В войну вступают: " + joined.join(", ") + ".";
        }
        addLog(G, text, "war", sideA.concat(sideB));

        calls.forEach(function (c) {
            G.pending.push(c);
        });

        // Война бьёт по слабым соседям: торговля рушится, начинается кризис
        G.nations.forEach(function (n) {
            if (!n.alive || sideA.indexOf(n.id) >= 0 || sideB.indexOf(n.id) >= 0) {
                return;
            }
            if (!(areNeighbors(G, n.id, a) || areNeighbors(G, n.id, b)) || !isWeak(G, n.id)) {
                return;
            }
            const before = n.crisis;
            n.crisis = Math.max(n.crisis, 10 + Math.floor(Math.random() * 9));
            if (before <= 0 && (n.id === G.player || (G.player >= 0 && areNeighbors(G, n.id, G.player)))) {
                addLog(G, "Кризис в стране " + n.name + ": рядом началась война, а казна слабая.", "bad", [n.id]);
            }
            if (n.id === G.player && before <= 0) {
                G.events.push({ type: "crisis" });
            }
        });
        return { ok: true, joined: joined };
    }

    function startWar(G, x, y, main) {
        if (atWar(G, x, y) || x === y) {
            return;
        }
        G.wars[key(x, y)] = { start: G.turn, attacker: x, taken: {}, main: Boolean(main) };
        delete G.naps[key(x, y)];
        delete G.truces[key(x, y)];
    }

    function makePeace(G, a, b) {
        const w = G.wars[key(a, b)];
        if (!w) {
            return { ok: false, why: "Войны нет." };
        }
        delete G.wars[key(a, b)];
        G.truces[key(a, b)] = G.turn + 10;
        addRel(G, a, b, 15);
        addLog(G, "Мир: " + G.nations[a].name + " и " + G.nations[b].name + ". Перемирие на 10 лет.", "peace", [a, b]);
        return { ok: true };
    }

    function warScore(G, a, b) {
        const w = G.wars[key(a, b)];
        if (!w) {
            return 0;
        }
        const taken = (w.taken && w.taken[a]) || 0;
        const sa = strength(G, a);
        const sb = strength(G, b);
        return taken * 15 + Math.round(((sa - sb) / Math.max(10, sa + sb)) * 60);
    }

    // Согласится ли ИИ b на мир с a, и почему
    function aiPeaceAnswer(G, b, a) {
        const w = G.wars[key(a, b)];
        if (!w) {
            return { yes: false, why: "Войны нет." };
        }
        const B = G.nations[b];
        const years = G.turn - w.start;
        const score = warScore(G, b, a);
        if (score < -10) {
            return { yes: true, why: "Они проигрывают и рады миру." };
        }
        if ((B.weary || 0) > 55) {
            return { yes: true, why: "Их народ устал от войны и требует мира." };
        }
        if (years > 6 + Math.round(B.aggr * 8)) {
            return { yes: true, why: "Они устали от долгой войны." };
        }
        if (B.stability < 25) {
            return { yes: true, why: "В их стране неспокойно, им не до войны." };
        }
        if (score > 10) {
            return { yes: false, why: "Они побеждают и хотят продолжать." };
        }
        if (years < 3) {
            return { yes: false, why: "Война только началась." };
        }
        return Math.random() < 0.4 + B.caution * 0.3
            ? { yes: true, why: "Они согласны закончить войну." }
            : { yes: false, why: "Пока не готовы мириться." };
    }

    function aiAllianceAnswer(G, b, a) {
        const r = getRel(G, a, b);
        if (atWar(G, a, b)) {
            return { yes: false, why: "Вы воюете." };
        }
        if (allied(G, a, b)) {
            return { yes: false, why: "Вы уже союзники." };
        }
        if (alliesOf(G, b).length >= 3) {
            return { yes: false, why: "У них уже три союзника." };
        }
        const shared = enemiesOf(G, a).some(function (e) { return atWar(G, b, e.id); }) ||
            threatOf(G, b) >= 0 && threatOf(G, b) === threatOf(G, a);
        if (alliesOf(G, b).some(function (n) { return atWar(G, a, n.id); })) {
            return { yes: false, why: "Их союзник воюет с вами." };
        }
        if (r >= 60 || (r >= 35 && shared)) {
            return { yes: true, why: "Союз заключён." };
        }
        return { yes: false, why: "Им нужно больше доверия: отношения " + r + ", а нужно 60 (или 35 при общем враге)." };
    }

    function aiNapAnswer(G, b, a) {
        const r = getRel(G, a, b);
        if (atWar(G, a, b)) {
            return { yes: false, why: "Сначала заключите мир." };
        }
        if (napUntil(G, a, b) > G.turn) {
            return { yes: false, why: "Пакт уже действует." };
        }
        if (r >= 5) {
            return { yes: true, why: "Пакт о ненападении на 15 лет." };
        }
        return { yes: false, why: "Отношения " + r + ", нужно хотя бы 5." };
    }

    function makeAlliance(G, a, b) {
        G.allies[key(a, b)] = { since: G.turn };
        delete G.naps[key(a, b)];
        addRel(G, a, b, 10);
        addLog(G, "Союз: " + G.nations[a].name + " и " + G.nations[b].name + ".", "dip", [a, b]);
    }

    function breakAlliance(G, a, b) {
        if (!allied(G, a, b)) {
            return { ok: false, why: "Союза нет." };
        }
        delete G.allies[key(a, b)];
        addRel(G, a, b, -25);
        addLog(G, G.nations[a].name + " разрывает союз с " + G.nations[b].name + ".", "dip", [a, b]);
        return { ok: true };
    }

    function makeNap(G, a, b) {
        G.naps[key(a, b)] = G.turn + 15;
        addRel(G, a, b, 5);
        addLog(G, "Пакт о ненападении: " + G.nations[a].name + " и " + G.nations[b].name + ".", "dip", [a, b]);
    }

    function gift(G, a, b) {
        const A = G.nations[a];
        const cost = 25;
        if (A.gold < cost) {
            return { ok: false, why: "Подарок стоит " + money(25) + "." };
        }
        A.gold -= cost;
        G.nations[b].gold += cost;
        const before = getRel(G, a, b);
        addRel(G, a, b, before > 50 ? 6 : 12);
        return { ok: true, rel: getRel(G, a, b) };
    }

    // Шпионаж: на год открывает земли страны и её войско, но шпионов могут поймать
    const SPY_COST = 15;
    const SPY_MONTHS = 12;

    function monthIndex(G) {
        return G.year * 12 + G.month;
    }

    function spyChance(G, a, b) {
        const B = G.nations[b];
        let c = 0.7;
        if (atWar(G, a, b)) {
            c -= 0.15;
        }
        if (B.stability > 70) {
            c -= 0.1;
        }
        if (B.gov === "tribes") {
            c += 0.1;
        }
        return Math.max(0.35, Math.min(0.85, c));
    }

    function spyLeft(G, b) {
        const until = G.spies && G.spies[b];
        return until ? Math.max(0, until - monthIndex(G)) : 0;
    }

    // Шпионы — люди: их нанимают за деньги и посылают в страну. Поймают — шпион пропал
    const AGENT_COST = 12;
    const AGENT_MAX = 6;

    function agentsOf(G, id) {
        const n = G.nations[id];
        return n.agents === undefined ? 1 : n.agents;
    }

    function hireAgent(G, id) {
        const n = G.nations[id];
        const busy = (G.spyOps || []).filter(function (o) { return o.owner === id; }).length;
        if (agentsOf(G, id) + busy >= AGENT_MAX) {
            return { ok: false, why: "Шпионов уже " + AGENT_MAX + ", больше не нужно." };
        }
        if (n.gold < AGENT_COST) {
            return { ok: false, why: "Шпион стоит " + money(AGENT_COST) + "." };
        }
        n.gold -= AGENT_COST;
        n.agents = agentsOf(G, id) + 1;
        return { ok: true, agents: n.agents };
    }

    // Шпион на задании: вернётся домой, когда задание кончится
    function sendAgent(G, a, b, months, kind) {
        G.spyOps = G.spyOps || [];
        G.nations[a].agents = agentsOf(G, a) - 1;
        G.spyOps.push({ owner: a, target: b, until: monthIndex(G) + months, kind: kind });
    }

    function agentsBack(G) {
        const now = monthIndex(G);
        (G.spyOps || []).forEach(function (o) {
            if (o.until <= now && G.nations[o.owner] && G.nations[o.owner].alive) {
                G.nations[o.owner].agents = agentsOf(G, o.owner) + 1;
                G.events.push({ type: "agentBack", owner: o.owner, target: o.target });
            }
        });
        G.spyOps = (G.spyOps || []).filter(function (o) { return o.until > now; });
        G.nations.forEach(function (n) {
            if (n.tradeCutUntil && n.tradeCutUntil <= now) {
                n.tradeCutUntil = 0;
                G._res = {};
            }
        });
    }

    function spyCaught(G, a, b, what) {
        const A = G.nations[a];
        A.agents = agentsOf(G, a) - 1;
        addRel(G, a, b, -25);
        addLog(G, "В стране " + G.nations[b].name + " поймали шпиона из страны " + A.name + (what ? " (" + what + ")" : "") + ".", "dip", [a, b]);
        return { ok: true, caught: true, rel: getRel(G, a, b) };
    }

    // Разведка: на год видны земли страны, её войска, торговые пути и столица
    function spy(G, a, b) {
        const B = G.nations[b];
        if (!B || !B.alive || a === b) {
            return { ok: false, why: "Этой страны больше нет." };
        }
        if (spyLeft(G, b) > 0) {
            return { ok: false, why: "Наш шпион уже там." };
        }
        if (agentsOf(G, a) <= 0) {
            return { ok: false, why: "Свободных шпионов нет. Наймите шпиона." };
        }
        G.spies = G.spies || {};
        if (Math.random() < spyChance(G, a, b)) {
            G.spies[b] = monthIndex(G) + SPY_MONTHS;
            sendAgent(G, a, b, SPY_MONTHS, "intel");
            return { ok: true, caught: false, months: SPY_MONTHS };
        }
        return spyCaught(G, a, b, "разведка");
    }

    // Диверсии: trade — перерезать их торговые пути на полгода, build — сжечь стройки,
    // unrest — посеять смуту (настроение и порядок падают)
    const SABOTAGE = {
        trade: { name: "Перерезать торговлю", note: "их торговые пути встанут на полгода" },
        build: { name: "Сжечь стройки", note: "все их стройки пропадут, казна потеряет" },
        unrest: { name: "Посеять смуту", note: "народ злее, порядок ниже" }
    };

    function sabotage(G, a, b, kind) {
        const A = G.nations[a];
        const B = G.nations[b];
        if (!B || !B.alive || a === b || !SABOTAGE[kind]) {
            return { ok: false, why: "Нельзя." };
        }
        if (agentsOf(G, a) <= 0) {
            return { ok: false, why: "Свободных шпионов нет. Наймите шпиона." };
        }
        const chance = Math.max(0.25, spyChance(G, a, b) - 0.15);
        if (Math.random() >= chance) {
            return spyCaught(G, a, b, SABOTAGE[kind].name.toLowerCase());
        }
        let text = "";
        if (kind === "trade") {
            B.tradeCutUntil = monthIndex(G) + 6;
            G._res = {};
            text = "Торговые пути страны " + B.name + " перерезаны на полгода.";
        } else if (kind === "build") {
            let n = 0;
            G.provinces.forEach(function (p) {
                if (p.owner === b && p.build) {
                    p.build = null;
                    n++;
                }
            });
            B.gold = Math.max(0, B.gold - 10);
            text = n ? "Сожжено строек: " + n + "." : "Строек не было, но казна пострадала.";
        } else {
            B.mood = Math.max(-100, (B.mood === undefined ? 20 : B.mood) - 30);
            B.stability = Math.max(0, B.stability - 10);
            text = "В стране " + B.name + " смута: народ недоволен.";
        }
        sendAgent(G, a, b, 2, "sabotage");
        return { ok: true, caught: false, text: text };
    }

    // Кто для страны самая большая угроза (сильный недружелюбный сосед)
    function threatOf(G, id) {
        const own = Math.max(5, strength(G, id));
        let best = -1;
        let bestScore = 0;
        G.nations.forEach(function (n) {
            if (!n.alive || n.id === id || allied(G, id, n.id)) {
                return;
            }
            if (!areNeighbors(G, id, n.id)) {
                return;
            }
            const s = strength(G, n.id) / own;
            const r = getRel(G, id, n.id);
            const score = s * (1 - r / 120) * (atWar(G, id, n.id) ? 2 : 1);
            if (s > 1.1 && r < 30 && score > bestScore) {
                bestScore = score;
                best = n.id;
            }
        });
        return best;
    }

    /* =====================================================
       ПРОСЬБЫ К ИГРОКУ
       ===================================================== */

    function answerRequest(G, index, yes) {
        const r = G.pending[index];
        if (!r) {
            return { ok: false };
        }
        G.pending.splice(index, 1);
        const me = G.player;
        if (r.type === "peace") {
            if (yes && atWar(G, me, r.from)) {
                makePeace(G, me, r.from);
            }
        } else if (r.type === "alliance") {
            if (yes && !atWar(G, me, r.from)) {
                makeAlliance(G, me, r.from);
            } else if (!yes) {
                addRel(G, me, r.from, -5);
            }
        } else if (r.type === "nap") {
            if (yes) {
                makeNap(G, me, r.from);
            }
        } else if (r.type === "call") {
            if (!G.nations[r.from].alive || !G.nations[r.against].alive) {
                return { ok: true };
            }
            if (yes) {
                startWar(G, me, r.against, false);
                addRel(G, me, r.from, 10);
                addLog(G, G.nations[me].name + " вступает в войну на стороне " + G.nations[r.from].name + " против " + G.nations[r.against].name + ".", "war", [me, r.from, r.against]);
            } else {
                addRel(G, me, r.from, -25);
                if (r.defensive) {
                    delete G.allies[key(me, r.from)];
                    addLog(G, G.nations[r.from].name + " разрывает союз: вы не пришли на помощь.", "dip", [me, r.from]);
                }
            }
        }
        return { ok: true };
    }

    /* =====================================================
       ИИ СОПЕРНИКОВ
       ===================================================== */

    function aiDiplomacy(G, id) {
        const n = G.nations[id];
        const own = Math.max(5, strength(G, id));
        const wars = enemiesOf(G, id);

        // Торговые договоры с теми, кто нравится
        if (Math.random() < 0.6 && tradePartners(G, id).length < 4) {
            const tc = G.nations.filter(function (m) {
                return m.alive && m.id !== id && m.id !== G.player && !atWar(G, id, m.id) && !trading(G, id, m.id) && getRel(G, id, m.id) >= 5;
            }).sort(function (a, b) { return tradeDealValue(G, b.id, id) - tradeDealValue(G, a.id, id); })[0];
            if (tc && aiTradeAnswer(G, tc.id, id).yes) {
                makeTrade(G, id, tc.id);
            }
        }

        // Мир, если война идёт плохо или затянулась
        wars.forEach(function (e) {
            const ans = aiPeaceAnswer(G, id, e.id);
            if (!ans.yes || Math.random() > 0.6) {
                return;
            }
            if (e.id === G.player) {
                if (!G.pending.some(function (r) { return r.type === "peace" && r.from === id; })) {
                    G.pending.push({ type: "peace", from: id });
                }
            } else if (aiPeaceAnswer(G, e.id, id).yes) {
                makePeace(G, id, e.id);
            }
        });

        // Союзы против угрозы
        const threat = threatOf(G, id);
        if (threat >= 0 && alliesOf(G, id).length < 3 && Math.random() < 0.35) {
            const cands = G.nations.filter(function (m) {
                return m.alive && m.id !== id && m.id !== threat && !allied(G, id, m.id) &&
                    !atWar(G, id, m.id) && !allied(G, m.id, threat) && getRel(G, id, m.id) >= 35;
            }).sort(function (a, b) { return getRel(G, id, b.id) - getRel(G, id, a.id); });
            const c = cands[0];
            if (c) {
                if (c.id === G.player) {
                    if (!G.pending.some(function (r) { return r.type === "alliance" && r.from === id; })) {
                        G.pending.push({ type: "alliance", from: id });
                    }
                } else if (aiAllianceAnswer(G, c.id, id).yes) {
                    makeAlliance(G, id, c.id);
                }
            }
        }

        // Пакт о ненападении с сильным соседом
        if (threat >= 0 && n.caution > 0.5 && getRel(G, id, threat) >= 5 && napUntil(G, id, threat) <= G.turn &&
            !atWar(G, id, threat) && Math.random() < 0.2) {
            if (threat === G.player) {
                if (!G.pending.some(function (r) { return r.type === "nap" && r.from === id; })) {
                    G.pending.push({ type: "nap", from: id });
                }
            } else if (aiNapAnswer(G, threat, id).yes) {
                makeNap(G, id, threat);
            }
        }

        // Ищем друзей против угрозы: подарок тому, с кем почти дружим
        if (threat >= 0 && n.gold > 60 && Math.random() < 0.3) {
            const friend = G.nations.filter(function (m) {
                const r = getRel(G, id, m.id);
                return m.alive && m.id !== id && m.id !== threat && m.id !== G.player &&
                    !allied(G, id, m.id) && !atWar(G, id, m.id) && r >= 10 && r < 40;
            }).sort(function (a, b) { return getRel(G, id, b.id) - getRel(G, id, a.id); })[0];
            if (friend) {
                gift(G, id, friend.id);
            }
        }

        // Дружественный союз и без угрозы
        if (alliesOf(G, id).length < 2 && Math.random() < 0.08) {
            const friend = G.nations.filter(function (m) {
                return m.alive && m.id !== id && !allied(G, id, m.id) && !atWar(G, id, m.id) &&
                    getRel(G, id, m.id) >= 60;
            })[0];
            if (friend) {
                if (friend.id === G.player) {
                    if (!G.pending.some(function (r) { return r.type === "alliance" && r.from === id; })) {
                        G.pending.push({ type: "alliance", from: id });
                    }
                } else if (aiAllianceAnswer(G, friend.id, id).yes) {
                    makeAlliance(G, id, friend.id);
                }
            }
        }

        // Подарок сильному соседу, если страшно
        if (threat >= 0 && n.caution > 0.6 && n.gold > 90 && getRel(G, id, threat) < 20 && Math.random() < 0.25) {
            gift(G, id, threat);
        }

        // Разрыв союза с тем, кто стал врагом в душе
        alliesOf(G, id).forEach(function (m) {
            if (getRel(G, id, m.id) < -10 && Math.random() < 0.3) {
                breakAlliance(G, id, m.id);
            }
        });

        // Новая война: слабый сосед, плохие отношения, нет договоров
        if (wars.length === 0 && n.stability > 30 && G.turn > 2) {
            const cands = G.nations.filter(function (m) {
                if (!m.alive || m.id === id || allied(G, id, m.id)) {
                    return false;
                }
                if (napUntil(G, id, m.id) > G.turn || truceUntil(G, id, m.id) > G.turn) {
                    return false;
                }
                return areNeighbors(G, id, m.id);
            }).map(function (m) {
                let theirs = strength(G, m.id);
                alliesOf(G, m.id).forEach(function (x) {
                    theirs += strength(G, x.id) * 0.5;
                });
                let mine = own;
                alliesOf(G, id).forEach(function (x) {
                    mine += strength(G, x.id) * 0.3;
                });
                return { id: m.id, ratio: mine / Math.max(3, theirs), rel: getRel(G, id, m.id) };
            }).filter(function (c) {
                return c.ratio > 1.5 - n.aggr * 0.3 && c.rel < 5 + n.aggr * 15;
            }).sort(function (a, b) { return (b.ratio - b.rel / 50) - (a.ratio - a.rel / 50); });
            const c = cands[0];
            // Игрока ИИ трогает реже в первые годы, чтобы было время освоиться
            const playerShield = c && c.id === G.player && G.turn < 8;
            if (c && !playerShield && Math.random() < n.aggr * 0.12) {
                declareWar(G, id, c.id);
            }
        }
    }

    function frontDistances(G, id, isTarget) {
        const P = G.provinces;
        const dist = new Int32Array(P.length).fill(-1);
        const queue = [];
        P.forEach(function (p) {
            if (p.owner !== id) {
                return;
            }
            if (p.nb.some(function (q) { return isTarget(P[q]); })) {
                dist[p.id] = 0;
                queue.push(p.id);
            }
        });
        for (let qi = 0; qi < queue.length; qi++) {
            const p = P[queue[qi]];
            p.nb.forEach(function (q) {
                if (P[q].owner === id && dist[q] < 0) {
                    dist[q] = dist[p.id] + 1;
                    queue.push(q);
                }
            });
        }
        return dist;
    }

    function aiTroopType(G, id) {
        const m = GOV_MIX[G.nations[id].gov];
        const iron = minesOf(G, id).iron > 0;
        let x = Math.random();
        for (let i = 0; i < TROOP_KEYS.length; i++) {
            const k = TROOP_KEYS[i];
            let w = k === "xbow" ? (iron ? 0.15 : 0) : m[k];
            if (iron && k === "sword") {
                w -= 0.1;
            }
            x -= w;
            if (x <= 0) {
                return k;
            }
        }
        return "spear";
    }

    function aiEconomy(G, id) {
        const n = G.nations[id];
        const P = G.provinces;
        const own = ownedBy(G, id);
        if (!own.length) {
            return;
        }
        const wars = enemiesOf(G, id);
        const threat = threatOf(G, id);
        const hostile = function (p) {
            return p.owner >= 0 && p.owner !== id && (atWar(G, id, p.owner) || p.owner === threat);
        };
        const dist = frontDistances(G, id, hostile);
        const front = own.filter(function (p) { return dist[p.id] === 0; });
        const dev = sumDev(G, id);
        const army = strength(G, id);
        const wantArmy = dev * (1.2 + n.aggr * 0.8) * (wars.length ? 1.5 : 1);

        // Курс страны
        if (G.turn - n.focusTurn >= 5) {
            let f = "trade";
            if (n.stability < 35) {
                f = "order";
            } else if (wars.length || threat >= 0) {
                f = "army";
            } else if (n.caution > 0.6) {
                f = "growth";
            }
            setFocus(G, id, f);
        }

        // Войско
        const reserve = wars.length ? 5 : 25;
        if (army < wantArmy && n.gold > reserve) {
            const places = front.length ? front : own;
            let guard = 0;
            while (n.gold > reserve + 6 && n.manpower >= 3 && guard++ < 20) {
                const p = places[Math.floor(Math.random() * places.length)];
                const type = aiTroopType(G, id);
                const r = recruit(G, id, p.id, Math.min(5, Math.floor((n.gold - reserve) / recruitCost(G, id, type))), type);
                if (!r.ok) {
                    break;
                }
                if (strength(G, id) >= wantArmy) {
                    break;
                }
            }
        }

        // Фермы, если еды не хватает
        const ecoNow = economy(G, id);
        if (ecoNow.food < 0 || n.food < ecoNow.eat * 0.3) {
            const fp = own.filter(function (p) { return (p.farm || 0) < 3 && !p.build; })
                .sort(function (a, b) { return TERRAIN[b.terrain].food * b.pop - TERRAIN[a.terrain].food * a.pop; })[0];
            if (fp && n.gold > farmCost(fp) + 5) {
                buildFarm(G, id, fp.id);
            }
        }

        // Рудники: ресурсы окупаются быстрее всего
        const mineSpot = own.filter(function (p) { return p.res && !p.mine && !p.build; })
            .sort(function (a, b) { return RESOURCES[b.res].income - RESOURCES[a.res].income; })[0];
        if (mineSpot && n.gold > mineCost(mineSpot) + (wars.length ? 30 : 15)) {
            buildMine(G, id, mineSpot.id);
        }

        // Развитие и крепости в мирное время
        if (!wars.length && n.gold > 70) {
            if (threat >= 0 && front.length && Math.random() < 0.4) {
                const f = front.sort(function (a, b) { return b.dev - a.dev; })[0];
                if (f.fort < 2 && !f.build && n.gold > fortCost(f) + 30) {
                    fortify(G, id, f.id);
                }
            }
            const cand = own.filter(function (p) { return p.dev < 6 && !p.build; })
                .sort(function (a, b) { return developCost(G, id, a) - developCost(G, id, b); })[0];
            if (cand && n.gold > developCost(G, id, cand) + 30) {
                develop(G, id, cand.id);
            }
        }
    }

    function aiMilitary(G, id) {
        const n = G.nations[id];
        const P = G.provinces;
        const wars = enemiesOf(G, id);
        const isEnemy = function (p) {
            return p.owner >= 0 && p.owner !== id && atWar(G, id, p.owner);
        };
        const isTarget = function (p) {
            return isEnemy(p) || (p.owner === -1 && (wars.length === 0 || Math.random() < 0.3));
        };
        const threat = threatOf(G, id);
        const danger = function (p) {
            return p.owner >= 0 && p.owner !== id && (atWar(G, id, p.owner) || p.owner === threat);
        };
        const margin = 1.25 - n.aggr * 0.15;
        const sent = incoming(G, id);

        // 1. Атаки на соседние провинции (не больше трёх походов за раз)
        let attacks = 0;
        ownedBy(G, id).sort(function (a, b) { return b.army - a.army; }).forEach(function (p) {
            if (p.army <= 1 || attacks >= 3) {
                return;
            }
            const keep = p.nb.some(function (q) { return danger(P[q]); }) || n.capital === p.id ? Math.max(1, Math.ceil(p.army * 0.3)) : 1;
            const targets = moveOptions(G, p.id).filter(function (o) {
                return o.kind === "attack" && isTarget(P[o.to]) && !sent[o.to] && (!o.sea || wars.length > 0 || n.gold > 60);
            }).map(function (o) {
                const t = P[o.to];
                const def = Math.max(0.5, defenseOf(G, t)) / (o.sea ? 0.7 : 1) / armyBonus(G, id);
                return { o: o, def: def, value: t.dev + (t.res ? 2 : 0) + (t.owner >= 0 && G.nations[t.owner].capital === t.id ? 4 : 0) };
            }).sort(function (a, b) { return (b.value / b.def) - (a.value / a.def); });
            for (let i = 0; i < targets.length; i++) {
                const t = targets[i];
                const avail = p.army - keep;
                if (avail <= 0) {
                    break;
                }
                if (avail > t.def * margin) {
                    const units = Math.min(avail, Math.ceil(t.def * 1.7) + 2);
                    const dest = P[t.o.to].city;
                    const route = findPath(G, id, p.city, dest, p.mix);
                    if (!route || route.days > 160 || n.gold < pathSeaCost(units, route) + 5) {
                        continue;
                    }
                    const r = orderMarch(G, id, p.id, units, dest, route);
                    if (r.ok) {
                        sent[t.o.to] = units;
                        attacks++;
                    }
                    break;
                }
            }
        });

        // 2. Подтягиваем войска к фронту
        const dist = frontDistances(G, id, function (q) { return isTarget(q) || danger(q); });
        ownedBy(G, id).forEach(function (p) {
            if (p.army <= 2 || dist[p.id] <= 0) {
                return;
            }
            let best = -1;
            let bestD = dist[p.id];
            p.nb.forEach(function (q) {
                if (P[q].owner === id && dist[q] >= 0 && dist[q] < bestD) {
                    bestD = dist[q];
                    best = q;
                }
            });
            // Столицу не оставляем совсем без защиты
            const keep = n.capital === p.id ? Math.max(1, Math.ceil(p.army * 0.4)) : 1;
            if (best >= 0 && p.army - keep >= 2) {
                const route = findPath(G, id, p.city, P[best].city, p.mix);
                if (route && route.days < 150) {
                    orderMarch(G, id, p.id, p.army - keep, P[best].city, route);
                }
            }
        });

        // 3. Если дорог по суше к врагу нет: высадка морем
        if (wars.length && n.gold > 40) {
            const landFront = ownedBy(G, id).some(function (p) { return p.nb.some(function (q) { return isEnemy(P[q]); }); });
            if (!landFront) {
                const coast = ownedBy(G, id).filter(function (p) { return p.coastal && p.army > 3; })
                    .sort(function (a, b) { return b.army - a.army; });
                coast.slice(0, 2).forEach(function (p) {
                    const opts = p.links.filter(function (l) { return isEnemy(P[l.to]) && !sent[l.to]; })
                        .map(function (l) { return { l: l, def: Math.max(0.5, defenseOf(G, P[l.to])) / 0.7 }; })
                        .sort(function (a, b) { return a.def - b.def; });
                    const t = opts[0];
                    if (t && p.army - 1 > t.def * margin) {
                        const units = Math.min(p.army - 1, Math.ceil(t.def * 1.7) + 2);
                        const route = findPath(G, id, p.city, P[t.l.to].city, p.mix);
                        if (route && n.gold >= pathSeaCost(units, route) + 5) {
                            if (orderMarch(G, id, p.id, units, P[t.l.to].city, route).ok) {
                                sent[t.l.to] = units;
                            }
                        }
                    }
                });
            }
        }
    }

    /* =====================================================
       ПОХОДЫ: ВОЙСКА ИДУТ ПО МЕЛКИМ ПРОВИНЦИЯМ
       ===================================================== */

    function dirtyRegion(G, pid) {
        (G.dirtyRegions = G.dirtyRegions || new Set()).add(pid);
    }

    function dirtySub(G, sid) {
        (G.dirtySubs = G.dirtySubs || new Set()).add(sid);
    }

    function subOwner(G, sid) {
        return G.provinces[G.geo.subs[sid].region].owner;
    }

    // Сколько дней идти между соседними мелкими провинциями
    function edgeDays(G, a, b, sea, mix) {
        const S = G.geo.subs;
        const A = S[a];
        const B = S[b];
        const d = Math.hypot(A.x - B.x, A.y - B.y);
        if (sea) {
            return Math.max(10, Math.round(d / 1.8 + 8));
        }
        const t = TERRAIN[G.provinces[B.region].terrain];
        return Math.max(4, Math.round(d / 1.15 * (1 + t.def) / mixSpeed(mix)));
    }

    function canEnterSub(G, owner, sid) {
        const o = subOwner(G, sid);
        return o === owner || o === -1 || atWar(G, owner, o) || (o >= 0 && allied(G, owner, o));
    }

    function canStopSub(G, owner, sid) {
        const o = subOwner(G, sid);
        return o === owner || o === -1 || atWar(G, owner, o);
    }

    // Самый быстрый путь (своё и союзное быстрее, вражеское берётся с боем)
    function findPath(G, owner, from, to, mix) {
        const S = G.geo.subs;
        if (from === to) {
            return { path: [], days: 0, sea: [] };
        }
        if (!canStopSub(G, owner, to)) {
            return null;
        }
        const N = S.length;
        const dist = new Float64Array(N).fill(Infinity);
        const prev = new Int32Array(N).fill(-1);
        const done = new Uint8Array(N);
        const heap = [];
        const push = function (d, v) {
            heap.push([d, v]);
            let i = heap.length - 1;
            while (i > 0) {
                const pi = (i - 1) >> 1;
                if (heap[pi][0] <= heap[i][0]) {
                    break;
                }
                const t = heap[pi];
                heap[pi] = heap[i];
                heap[i] = t;
                i = pi;
            }
        };
        const pop = function () {
            const top = heap[0];
            const last = heap.pop();
            if (heap.length) {
                heap[0] = last;
                let i = 0;
                for (;;) {
                    const l = i * 2 + 1;
                    const r = l + 1;
                    let m = i;
                    if (l < heap.length && heap[l][0] < heap[m][0]) {
                        m = l;
                    }
                    if (r < heap.length && heap[r][0] < heap[m][0]) {
                        m = r;
                    }
                    if (m === i) {
                        break;
                    }
                    const t = heap[m];
                    heap[m] = heap[i];
                    heap[i] = t;
                    i = m;
                }
            }
            return top;
        };
        dist[from] = 0;
        push(0, from);
        while (heap.length) {
            const it = pop();
            const u = it[1];
            if (done[u]) {
                continue;
            }
            done[u] = 1;
            if (u === to) {
                break;
            }
            const relax = function (v, sea, cost) {
                if (done[v] || !canEnterSub(G, owner, v)) {
                    return;
                }
                let w = edgeDays(G, u, v, sea, mix);
                if (sea) {
                    w += 6 * (cost || 1);
                }
                const o = subOwner(G, v);
                if (o !== owner && !(o >= 0 && allied(G, owner, o)) && v !== to) {
                    w += G.provinces[S[v].region].city === v ? 40 : 6;
                }
                if (dist[u] + w < dist[v]) {
                    dist[v] = dist[u] + w;
                    prev[v] = u;
                    push(dist[v], v);
                }
            };
            S[u].nb.forEach(function (v) {
                relax(v, false);
            });
            S[u].links.forEach(function (l) {
                relax(l.to, true, l.cost);
            });
        }
        if (prev[to] < 0) {
            return null;
        }
        const path = [];
        let c = to;
        while (c !== from) {
            path.unshift(c);
            c = prev[c];
        }
        const sea = [];
        let days = 0;
        let at = from;
        path.forEach(function (q) {
            const isSea = S[at].nb.indexOf(q) < 0;
            if (isSea) {
                const l = S[at].links.filter(function (x) { return x.to === q; })[0];
                sea.push(l ? l.cost : 1);
            }
            days += edgeDays(G, at, q, isSea, mix);
            at = q;
        });
        return { path: path, days: days, sea: sea };
    }

    function pathSeaCost(units, route) {
        return route.sea.reduce(function (s, c) { return s + seaCost(units, c); }, 0);
    }

    function startEdge(G, a) {
        if (!a.path.length) {
            return;
        }
        a.sea = G.geo.subs[a.at].nb.indexOf(a.path[0]) < 0;
        a.edge = edgeDays(G, a.at, a.path[0], a.sea, a.mix);
        a.prog = 0;
    }

    function noWarText(G, owner, sid) {
        const o = subOwner(G, sid);
        if (o >= 0 && allied(G, owner, o)) {
            return "Это земли союзника: по ним можно пройти, но остановиться нельзя.";
        }
        return "С этой страной нет войны. Сначала объявите войну в «Дипломатии».";
    }

    // Отправить войско из области (оно стоит в городе) в мелкую провинцию to
    function orderMarch(G, owner, fromRegion, units, to, route) {
        const p = G.provinces[fromRegion];
        const n = G.nations[owner];
        units = Math.floor(units);
        if (p.owner !== owner) {
            return { ok: false, why: "Это не ваша провинция." };
        }
        if (units <= 0 || units > p.army) {
            return { ok: false, why: "Столько отрядов здесь нет." };
        }
        if (!canStopSub(G, owner, to)) {
            return { ok: false, why: noWarText(G, owner, to) };
        }
        const mix = cloneMix(p.mix);
        const r = route || findPath(G, owner, p.city, to, mix);
        if (!r || !r.path.length) {
            return { ok: false, why: "Туда не пройти: путь лежит через чужие земли без войны." };
        }
        const gold = pathSeaCost(units, r);
        if (gold > n.gold) {
            return { ok: false, why: "Перевезти войско морем стоит " + money(gold) + "." };
        }
        n.gold -= gold;
        p.army -= units;
        const a = { id: G.nextArmy++, owner: owner, units: units, mix: mix, at: p.city, path: r.path.slice(), prog: 0, edge: 0, sea: false, dest: to, sup: 100 };
        startEdge(G, a);
        G.armies.push(a);
        return { ok: true, army: a, days: r.days, gold: gold };
    }

    // Новый путь для войска в поле
    function redirectArmy(G, armyId, to) {
        const a = G.armies.filter(function (x) { return x.id === armyId; })[0];
        if (!a) {
            return { ok: false, why: "Этого войска уже нет." };
        }
        if (!canStopSub(G, a.owner, to)) {
            return { ok: false, why: noWarText(G, a.owner, to) };
        }
        const n = G.nations[a.owner];
        if (!a.path.length) {
            if (to === a.at) {
                return { ok: false, why: "Войско уже здесь." };
            }
            const r0 = findPath(G, a.owner, a.at, to, a.mix);
            if (!r0) {
                return { ok: false, why: "Туда не пройти: путь лежит через чужие земли без войны." };
            }
            const g0 = pathSeaCost(a.units, r0);
            if (g0 > n.gold) {
                return { ok: false, why: "Перевезти войско морем стоит " + money(g0) + "." };
            }
            n.gold -= g0;
            a.path = r0.path;
            a.dest = to;
            startEdge(G, a);
            return { ok: true, days: r0.days, gold: g0 };
        }
        const next = a.path[0];
        let r;
        if (to === next) {
            r = { path: [], days: 0, sea: [] };
        } else if (to === a.at && a.prog < a.edge / 2) {
            // Назад: разворачиваемся на месте
            const back = Math.max(1, Math.round(a.prog));
            a.path = [a.at];
            a.at = next;
            a.prog = Math.max(0, a.edge - a.prog);
            a.dest = to;
            return { ok: true, days: back, gold: 0 };
        } else {
            r = findPath(G, a.owner, next, to, a.mix);
        }
        if (!r) {
            return { ok: false, why: "Туда не пройти: путь лежит через чужие земли без войны." };
        }
        const gold = pathSeaCost(a.units, r);
        if (gold > n.gold) {
            return { ok: false, why: "Перевезти войско морем стоит " + money(gold) + "." };
        }
        n.gold -= gold;
        a.path = [next].concat(r.path);
        a.dest = to;
        return { ok: true, days: Math.max(0, Math.round(a.edge - a.prog)) + r.days, gold: gold };
    }

    function daysLeft(G, a) {
        if (!a.path.length) {
            return 0;
        }
        const S = G.geo.subs;
        let d = Math.max(0, a.edge - a.prog);
        let at = a.path[0];
        for (let i = 1; i < a.path.length; i++) {
            const q = a.path[i];
            d += edgeDays(G, at, q, S[at].nb.indexOf(q) < 0, a.mix);
            at = q;
        }
        return Math.round(d);
    }

    // Войску некуда идти: возвращается в ближайший свой город
    function sendHome(G, a) {
        const S = G.geo.subs;
        let best = null;
        ownedBy(G, a.owner).forEach(function (p) {
            const c = S[p.city];
            const d = Math.hypot(c.x - S[a.at].x, c.y - S[a.at].y);
            if (!best || d < best.d) {
                best = { p: p, d: d };
            }
        });
        if (!best) {
            removeArmy(G, a);
            return;
        }
        const r = findPath(G, a.owner, a.at, best.p.city, a.mix);
        if (r && r.path.length) {
            a.path = r.path;
            a.dest = best.p.city;
            startEdge(G, a);
        } else {
            mergeInto(G, best.p, a);
        }
    }

    function removeArmy(G, a) {
        if (a.gen) {
            if (a.units <= 0) {
                genLost(G, a);
            } else {
                unassignGeneral(G, a);
            }
        }
        const i = G.armies.indexOf(a);
        if (i >= 0) {
            G.armies.splice(i, 1);
        }
    }

    // Слить войско a с войском into (оба в поле, в одном месте)
    function joinArmy(G, into, a) {
        const si = into.sup === undefined ? 100 : into.sup;
        const sa = a.sup === undefined ? 100 : a.sup;
        into.sup = Math.round((si * into.units + sa * a.units) / Math.max(1, into.units + a.units));
        into.mix = blendMix(into.mix, into.units, a.mix, a.units);
        into.units += a.units;
        // Остаётся лучший полководец, второй возвращается в запас
        const ga = genOf(G, a);
        const gi = genOf(G, into);
        if (ga && (!gi || ga.level > gi.level)) {
            unassignGeneral(G, into);
            a.gen = null;
            ga.army = into.id;
            into.gen = ga.id;
        }
        removeArmy(G, a);
    }

    // Объединить свои войска, которые стоят в одной точке. Возвращает, сколько слилось
    function mergeArmies(G, owner, ids) {
        const list = G.armies.filter(function (a) {
            return a.owner === owner && ids.indexOf(a.id) >= 0 && !a.path.length;
        });
        let merged = 0;
        const byPlace = {};
        list.forEach(function (a) {
            (byPlace[a.at] = byPlace[a.at] || []).push(a);
        });
        Object.keys(byPlace).forEach(function (k) {
            const group = byPlace[k].sort(function (a, b) { return b.units - a.units; });
            for (let i = 1; i < group.length; i++) {
                joinArmy(G, group[0], group[i]);
                merged++;
            }
        });
        return merged;
    }

    // Войска, идущие на соединение: когда дошли до своей цели и та стоит там же, сливаются
    function gatherArmies(G) {
        G.armies.slice().forEach(function (a) {
            if (a.mergeWith === undefined || a.mergeWith === null || a.path.length || G.armies.indexOf(a) < 0) {
                return;
            }
            const t = G.armies.filter(function (x) { return x.id === a.mergeWith; })[0];
            if (!t || t.owner !== a.owner) {
                a.mergeWith = null;
                return;
            }
            if (t.path.length) {
                return;
            }
            if (t.at === a.at) {
                joinArmy(G, t, a);
            } else {
                a.mergeWith = null;
            }
        });
    }

    function mergeInto(G, p, a) {
        p.mix = blendMix(p.mix, p.army, a.mix, a.units);
        p.army += a.units;
        removeArmy(G, a);
    }

    function arrive(G, a) {
        const S = G.geo.subs;
        const P = G.provinces;
        const bySea = a.sea;
        const q = a.path.shift();
        a.at = q;
        a.prog = 0;
        const sb = S[q];
        const p = P[sb.region];
        // Вражеские войска, стоящие здесь: сражение в поле
        const foes = G.armies.filter(function (x) {
            return x !== a && x.at === q && !x.path.length && atWar(G, a.owner, x.owner);
        });
        for (let i = 0; i < foes.length; i++) {
            fieldBattle(G, a, foes[i], q);
            if (a.units <= 0) {
                removeArmy(G, a);
                return;
            }
        }
        const o = p.owner;
        if (o === a.owner) {
            if (sb.occ >= 0) {
                sb.occ = -1;
                dirtySub(G, q);
                G.events.push({ type: "freed", sub: q, owner: a.owner });
            }
            if (!a.path.length) {
                if (q === p.city && !a.hold) {
                    mergeInto(G, p, a);
                }
            } else {
                startEdge(G, a);
            }
            return;
        }
        if (o >= 0 && allied(G, a.owner, o)) {
            if (!a.path.length) {
                sendHome(G, a);
            } else {
                startEdge(G, a);
            }
            return;
        }
        if (o === -1 || atWar(G, a.owner, o)) {
            if (q === p.city) {
                const res = fight(G, a, sb.region, bySea);
                logBattle(G, res);
                if (!res.won) {
                    removeArmy(G, a);
                    return;
                }
                if (a.hold && !a.path.length && a.units > 1) {
                    // Армия игрока остаётся в поле, в городе оставляет один отряд
                    p.mix = cloneMix(a.mix);
                    p.army += 1;
                    a.units -= 1;
                } else if (!a.path.length || a.units <= 1) {
                    mergeInto(G, p, a);
                } else {
                    p.mix = cloneMix(a.mix);
                    p.army += 1;
                    a.units -= 1;
                    startEdge(G, a);
                }
                return;
            }
            if (sb.occ !== a.owner) {
                sb.occ = a.owner;
                dirtySub(G, q);
                G.events.push({ type: "occupied", sub: q, owner: a.owner, victim: o });
            }
            if (a.path.length) {
                startEdge(G, a);
            }
            return;
        }
        // Пока шли, война закончилась
        sendHome(G, a);
    }

    // Штурм города: против гарнизона области со стенами
    function fight(G, a, region, bySea) {
        const p = G.provinces[region];
        const defOwner = p.owner;
        const units = a.units;
        const att = units * (bySea ? landingMult(G, a.owner, region) : 1) * supplyMult(a) * genMult(G, a) * armyBonus(G, a.owner) * mixAtk(a.mix) * counter(a.mix, p.mix || GOV_MIX.free);
        const def = Math.max(0.3, defenseOf(G, p));
        const res = { ok: true, kind: "battle", from: -1, to: region, attacker: a.owner, defender: defOwner, units: units, defenders: p.army };
        if (att > def) {
            const lost = Math.min(units - 1, Math.round(units * (def / att) * 0.6));
            res.won = true;
            res.attLoss = lost;
            res.defLoss = p.army;
            a.units = units - lost;
            p.army = 0;
            p.guard = 0;
            genWin(G, a);
            captureProvince(G, region, a.owner);
        } else {
            const defLoss = Math.min(p.army, Math.round(p.army * (att / def) * 0.5));
            res.won = false;
            res.attLoss = units;
            res.defLoss = defLoss;
            p.army -= defLoss;
            p.guard = Math.max(0, (p.guard || 0) - Math.round((p.guard || 0) * (att / def) * 0.5));
            a.units = 0;
            genLost(G, a);
        }
        if (defOwner >= 0) {
            const w = G.wars[key(a.owner, defOwner)];
            if (w) {
                w.battles = (w.battles || 0) + 1;
            }
        }
        G.events.push({ type: "battle", pid: region, sub: p.city, attacker: a.owner, defender: defOwner, won: res.won, attLoss: res.attLoss, defLoss: res.defLoss });
        warStrain(G, res.won ? defOwner : a.owner, res.won ? a.owner : defOwner, region, (res.attLoss || 0) + (res.defLoss || 0));
        return res;
    }

    // Сражение двух войск в поле
    function fieldBattle(G, a, f, q) {
        const t = TERRAIN[G.provinces[G.geo.subs[q].region].terrain];
        // Без случайности: решают число, род войск, снабжение, местность и полководец
        // Обе стороны считаются одинаково: средняя сила рода войск в атаке и обороне
        const att = a.units * (mixAtk(a.mix) + mixDef(a.mix)) / 2 * counter(a.mix, f.mix) * armyBonus(G, a.owner) * supplyMult(a) * genMult(G, a);
        const def = f.units * (mixAtk(f.mix) + mixDef(f.mix)) / 2 * counter(f.mix, a.mix) * armyBonus(G, f.owner) * supplyMult(f) * genMult(G, f) * (1 + t.def * 0.5);
        let won;
        if (att > def) {
            a.units = Math.max(1, a.units - Math.round(a.units * (def / att) * 0.5));
            f.units = 0;
            genWin(G, a);
            genLost(G, f);
            removeArmy(G, f);
            won = true;
        } else {
            f.units = Math.max(1, f.units - Math.round(f.units * (att / def) * 0.5));
            a.units = 0;
            genWin(G, f);
            genLost(G, a);
            won = false;
        }
        const sbName = G.geo.subs[q].name;
        const A = G.nations[a.owner];
        const F = G.nations[f.owner];
        addLog(G, "Битва у " + sbName + ": " + (won ? A.name + " разбивает войско " + F.name : F.name + " отбивается от " + A.name) + ".", "war", [a.owner, f.owner]);
        G.events.push({ type: "field", sub: q, attacker: a.owner, defender: f.owner, won: won });
        warStrain(G, won ? f.owner : a.owner, won ? a.owner : f.owner, G.geo.subs[q].region, 0);
    }

    // Куда идут войска страны (чтобы ИИ не слал два отряда в одно место)
    function incoming(G, owner) {
        const m = {};
        G.armies.forEach(function (a) {
            if (a.owner === owner) {
                m[a.dest] = (m[a.dest] || 0) + a.units;
            }
        });
        return m;
    }

    // Войска, которые стоят в поле: проверяем раз в месяц, можно ли там стоять
    function checkIdle(G) {
        const S = G.geo.subs;
        G.armies.slice().forEach(function (a) {
            if (a.path.length) {
                return;
            }
            const p = G.provinces[S[a.at].region];
            if (p.owner === a.owner) {
                if (a.at === p.city && !a.hold) {
                    mergeInto(G, p, a);
                }
                return;
            }
            if (p.owner === -1 || atWar(G, a.owner, p.owner)) {
                return;
            }
            sendHome(G, a);
        });
    }

    /* =====================================================
       ВРЕМЯ: ДНИ, МЕСЯЦЫ, ГОДЫ
       ===================================================== */

    // Сколько единиц пути проходит войско за игровой час и сколько дней стройки уходит за час.
    // Пути и стройки считаются в «днях» по старой мерке; при часах они идут быстрее
    const ARMY_PER_HOUR = 2;
    const BUILD_PER_HOUR = 1;

    // Один игровой час: войска идут, стройки строятся; раз в 24 часа наступает новый день
    function advanceHour(G) {
        if (G.ended) {
            return;
        }
        G.armies.slice().forEach(function (a) {
            if (G.armies.indexOf(a) < 0 || !a.path.length) {
                return;
            }
            a.prog += ARMY_PER_HOUR;
            if (a.prog >= a.edge) {
                arrive(G, a);
            }
        });
        gatherArmies(G);
        fleetHour(G);
        G.provinces.forEach(function (p) {
            if (p.build) {
                p.build.left -= BUILD_PER_HOUR;
                if (p.build.left <= 0) {
                    finishBuild(G, p);
                }
            }
        });
        G.hour = (G.hour || 0) + 1;
        if (G.hour >= 24) {
            G.hour = 0;
            advanceDay(G, true);
        }
    }

    // hourly: войска и стройки уже сдвинулись по часам, здесь только календарь, казна и прочее
    function advanceDay(G, hourly) {
        if (G.ended) {
            return;
        }
        // Войска в пути
        G.armies.slice().forEach(function (a) {
            if (hourly) {
                return;
            }
            if (G.armies.indexOf(a) < 0) {
                return;
            }
            if (!a.path.length) {
                return;
            }
            a.prog += 1;
            if (a.prog >= a.edge) {
                arrive(G, a);
            }
        });
        gatherArmies(G);
        // Стройки
        G.provinces.forEach(function (p) {
            if (p.build && !hourly) {
                p.build.left -= 1;
                if (p.build.left <= 0) {
                    finishBuild(G, p);
                }
            }
        });
        seaBattles(G);
        supplyDay(G);
        G.day++;
        if (G.day >= 30) {
            G.day = 0;
            G.month++;
            if (G.month >= 12) {
                G.month = 0;
                yearTick(G);
            }
            monthTick(G);
        }
    }

    /* =====================================================
       ЦЕНА ВОЙНЫ
       ===================================================== */

    // Битва: проигравший устаёт сильнее, край разорён, люди гибнут
    function warStrain(G, loser, winner, region, losses) {
        const L = G.nations[loser];
        const W = G.nations[winner];
        if (L && loser >= 0) {
            L.weary = Math.min(100, (L.weary || 0) + 3 + Math.min(4, losses * 0.05));
        }
        if (W && winner >= 0) {
            W.weary = Math.min(100, (W.weary || 0) + 0.7);
        }
        const p = G.provinces[region];
        if (p) {
            p.pop = Math.max(200, Math.round(p.pop * 0.95));
        }
    }

    function wearyMonth(G) {
        G.nations.forEach(function (n) {
            if (!n.alive) {
                return;
            }
            const wars = enemiesOf(G, n.id).length;
            const before = n.weary || 0;
            let w = before;
            if (wars) {
                let occupied = 0;
                ownedBy(G, n.id).forEach(function (p) {
                    const f = occFrac(G, p);
                    if (f > 0) {
                        occupied++;
                        // Враг на земле: деревни грабят, люди бегут
                        p.pop = Math.max(200, Math.round(p.pop * (1 - 0.025 * f)));
                        if (f >= 0.5 && p.dev > 1 && Math.random() < 0.05) {
                            p.dev--;
                            addLog(G, "Враг разорил " + p.name + " (" + n.name + "): сожжены деревни, земля обеднела.", "bad", [n.id]);
                        }
                    }
                });
                w += 1.2 + (wars - 1) * 0.8 + occupied * 0.6;
            } else {
                w -= 3;
            }
            w = Math.max(0, Math.min(100, w));
            n.weary = Math.round(w * 10) / 10;
            if (w > 30) {
                n.stability = Math.max(0, n.stability - w / 80);
            }
            // Народ требует мира: войско разбегается
            if (w >= 85) {
                G.armies.forEach(function (a) {
                    if (a.owner === n.id && a.units > 2 && Math.random() < 0.3) {
                        a.units = Math.max(1, a.units - Math.ceil(a.units * 0.02));
                    }
                });
            }
            [[40, "Народ устал от войны: доход и новобранцы убывают, недовольство растёт."],
                [70, "Страна истощена войной: люди бегут, казна пустеет. Пора искать мир."],
                [85, "Народ требует мира! Воины дезертируют из войск."]].forEach(function (th) {
                if (before < th[0] && w >= th[0]) {
                    addLog(G, n.name + ": " + th[1], "bad", [n.id]);
                    if (n.id === G.player) {
                        G.events.push({ type: "weary", level: th[0], text: th[1] });
                    }
                }
            });
        });
    }

    /* =====================================================
       НОВОСТИ МИРА: люди, беды, открытия
       ===================================================== */

    function plural(n, one, few, many) {
        const a = Math.abs(n) % 100;
        const b = a % 10;
        if (a > 10 && a < 20) {
            return many;
        }
        return b === 1 ? one : b >= 2 && b <= 4 ? few : many;
    }

    function pickR(arr) {
        return arr[Math.floor(Math.random() * arr.length)];
    }

    const DEATH_TRAGIC = ["упал с коня на охоте и разбился", "отравлен на пиру", "утонул при переправе через реку",
        "погиб от руки заговорщиков", "сгорел от лихорадки за три дня", "погиб, когда обрушился мост", "убит на поединке",
        "пропал в горах во время охоты"];
    const DEATH_OLD = ["скончался в преклонных годах", "умер во сне", "умер после долгой болезни"];
    const GEN_DEATH = ["упал с коня на учениях и разбился", "убит на поединке чести", "умер от лихорадки в лагере",
        "погиб от стрелы на разведке", "отравлен соперником", "утонул, переправляясь через реку"];
    const ARTS = ["художник", "скульптор", "поэт", "музыкант", "зодчий", "летописец"];

    function personName() {
        return PERSON_A[Math.floor(Math.random() * PERSON_A.length)] + PERSON_B[Math.floor(Math.random() * PERSON_B.length)];
    }

    const WORLD_NEWS = [
        { w: 5, fn: function (G, n, p) {
            const who = pickR(ARTS);
            n.mood = Math.min(100, (n.mood || 20) + 6);
            return ["Талантливый " + who + " " + personName() + " прибыл в город " + p.name + " (" + n.name + "). Горожане в восторге, настроение народа выросло.", "culture"];
        } },
        { w: 3, fn: function (G, n, p) {
            p.dev++;
            return ["Учёный " + personName() + " из города " + p.name + " (" + n.name + ") придумал новый плуг. Край стал богаче.", "culture"];
        } },
        { w: 3, fn: function (G, n, p) {
            n.stability = Math.min(100, n.stability + 4);
            return ["В городе " + p.name + " (" + n.name + ") зодчий " + personName() + " достроил великий храм. В стране стало спокойнее.", "culture"];
        } },
        { w: 3, fn: function (G, n, p) {
            n.mood = Math.min(100, (n.mood || 20) + 4);
            return [n.name + ": в городе " + p.name + " прошёл большой турнир. Победил рыцарь " + personName() + ".", "culture"];
        } },
        { w: 3, fn: function (G, n, p) {
            const g = Math.round(15 + Math.random() * 25);
            n.gold += g;
            return ["Близ города " + p.name + " (" + n.name + ") нашли богатую жилу. Казна выросла на " + g + " " + plural(g, "монету", "монеты", "монет") + ".", "economy"];
        } },
        { w: 3, fn: function (G, n, p) {
            n.food += 40;
            return [n.name + ": небывалый урожай в землях " + p.name + ". Амбары полны.", "economy"];
        } },
        { w: 2, fn: function (G, n, p) {
            n.gold += 10;
            return ["В город " + p.name + " (" + n.name + ") пришёл большой караван купца " + personName() + " с заморскими товарами.", "economy"];
        } },
        { w: 3, fn: function (G, n, p) {
            p.pop = Math.max(200, Math.round(p.pop * 0.9));
            if (p.dev > 1 && Math.random() < 0.4) {
                p.dev--;
            }
            return ["Большой пожар в городе " + p.name + " (" + n.name + "): сгорели целые улицы, много погибших.", "disaster"];
        } },
        { w: 2, fn: function (G, n, p) {
            p.pop = Math.max(200, Math.round(p.pop * 0.82));
            n.mood = Math.max(-100, (n.mood || 20) - 8);
            return ["Моровое поветрие в городе " + p.name + " (" + n.name + "): болезнь унесла много жизней.", "disaster"];
        } },
        { w: 2, fn: function (G, n, p) {
            n.food = Math.max(0, n.food - 30);
            return ["Наводнение в землях " + p.name + " (" + n.name + "): река смыла поля и амбары.", "disaster"];
        } },
        { w: 2, fn: function (G, n, p) {
            n.stability = Math.max(0, n.stability - 6);
            return [n.name + ": в городе " + p.name + " восстали крестьяне, их вожак — " + personName() + ". Порядок пошатнулся.", "disaster"];
        } },
        { w: 2, fn: function (G, n) {
            const gs = (G.generals || []).filter(function (g) { return g.owner === n.id; });
            if (!gs.length) {
                return null;
            }
            const g = pickR(gs);
            const a = G.armies.find(function (x) { return x.gen === g.id; });
            if (a) {
                a.gen = null;
            }
            G.generals.splice(G.generals.indexOf(g), 1);
            G.events.push({ type: "gendied", owner: n.id, name: g.name });
            return [n.name + ": полководец " + g.name + (g.level ? " (" + g.level + " ур.)" : "") + " " + pickR(GEN_DEATH) + ".", "ruler"];
        } },
        { w: 2, fn: function (G, n) {
            const others = G.nations.filter(function (m) { return m.alive && m.id !== n.id && !atWar(G, m.id, n.id); });
            if (!others.length) {
                return null;
            }
            const m = pickR(others);
            addRel(G, n.id, m.id, 20);
            return ["Свадьба: наследник " + n.name + " " + personName() + " женился на принцессе из " + m.name + ". Страны сблизились.", "ruler", [n.id, m.id]];
        } },
        { w: 2, fn: function (G, n, p) {
            if (!p.coastal) {
                return null;
            }
            const g = Math.min(n.gold, Math.round(10 + Math.random() * 20));
            n.gold -= g;
            return ["Пираты напали на побережье у " + p.name + " (" + n.name + ") и унесли " + g + " " + plural(g, "монету", "монеты", "монет") + ".", "disaster"];
        } },
        { w: 2, fn: function (G, n, p) {
            const en = enemiesOf(G, n.id);
            if (!en.length) {
                return null;
            }
            n.mood = Math.min(100, (n.mood || 20) + 3);
            return [n.name + ": воин " + personName() + " прославился в войне с " + pickR(en).name + ". О нём поют песни.", "war"];
        } }
    ];

    function worldNewsMonth(G) {
        const alive = G.nations.filter(function (n) { return n.alive; });
        if (!alive.length) {
            return;
        }
        let k = Math.random() < 0.55 ? 1 : 0;
        if (Math.random() < 0.15) {
            k++;
        }
        const total = WORLD_NEWS.reduce(function (s, e) { return s + e.w; }, 0);
        for (let i = 0; i < k; i++) {
            const n = pickR(alive);
            const own = ownedBy(G, n.id);
            if (!own.length) {
                continue;
            }
            const p = pickR(own);
            let r = Math.random() * total;
            let ev = WORLD_NEWS[0];
            for (let j = 0; j < WORLD_NEWS.length; j++) {
                r -= WORLD_NEWS[j].w;
                if (r <= 0) {
                    ev = WORLD_NEWS[j];
                    break;
                }
            }
            const res = ev.fn(G, n, p);
            if (res) {
                addLog(G, res[0], res[1], res[2] || [n.id]);
                if (n.id === G.player) {
                    G.events.push({ type: "news", text: res[0], kind: res[1] });
                }
            }
        }
    }

    function monthTick(G) {
        agentsBack(G);
        wearyMonth(G);
        worldNewsMonth(G);
        guardMonth(G);
        moodMonth(G);
        G.nations.forEach(function (n) {
            if (n.alive && n.id !== G.player) {
                aiGenerals(G, n.id);
                // Нанять полководца на войне, если свободных нет
                if (enemiesOf(G, n.id).length && !freeGenerals(G, n.id).length && generalsOf(G, n.id).length < 3 && n.gold > 60 && Math.random() < 0.15) {
                    hireGeneral(G, n.id, n.gold > 120 ? 1 : 0);
                }
            }
        });
        G.nations.forEach(function (n) {
            if (!n.alive) {
                return;
            }
            const eco = economy(G, n.id);
            n.gold = Math.round((n.gold + eco.net / 12) * 100) / 100;
            n.manpower = Math.min(eco.mpCap, n.manpower + eco.mpGain / 12);

            // Урожай собирают осенью, едят каждый месяц
            if (G.month === 8) {
                // Старые запасы портятся: больше двух лет еды не хранится
                n.food = Math.min(n.food, eco.eat * 1.5) + eco.harvest;
                if (n.id === G.player) {
                    G.events.push({ type: "harvest", amount: eco.harvest });
                }
            }
            n.food -= eco.eat / 12;
            const own = ownedBy(G, n.id);
            if (n.food < 0) {
                // Голод: люди уходят и гибнут, порядок падает, войско разбегается
                n.food = 0;
                n.stability = Math.max(0, n.stability - 2);
                own.forEach(function (p) {
                    p.pop = Math.max(200, Math.round(p.pop * 0.985));
                    if (p.army > 2 && Math.random() < 0.25) {
                        p.army--;
                    }
                });
                n.hungry = (n.hungry || 0) + 1;
                if (n.id === G.player && n.hungry % 4 === 1) {
                    addLog(G, "Голод: провизии не хватает, люди и воины страдают. Постройте фермы.", "bad", [n.id]);
                }
            } else {
                n.hungry = 0;
                own.forEach(function (p) {
                    const cap = p.dev * 2600 + p.subs.length * 600 + (p.farm || 0) * 1500;
                    if (p.pop < cap) {
                        p.pop = Math.min(cap, Math.round(p.pop * 1.002 + 5));
                    }
                });
            }

            // Кризис понемногу проходит
            if (n.crisis > 0) {
                n.crisis--;
                n.stability = Math.max(0, n.stability - 0.3);
            }
            // Казна пуста: часть войска разбегается
            if (n.gold < 0) {
                ownedBy(G, n.id).forEach(function (p) {
                    if (p.army > 1 && Math.random() < 0.3) {
                        p.army--;
                    }
                });
                if (n.id === G.player && G.month % 3 === 0) {
                    addLog(G, "Казна пуста: часть воинов уходит по домам.", "bad", [n.id]);
                }
            }
        });
        if (G.worldCrisis > 0) {
            G.worldCrisis--;
        }

        // Занятые деревни освобождаются, когда война кончилась
        G.geo.subs.forEach(function (sb) {
            if (sb.occ < 0) {
                return;
            }
            const o = G.provinces[sb.region].owner;
            const occN = G.nations[sb.occ];
            let clear = !occN || !occN.alive || o === sb.occ;
            if (!clear && o >= 0 && !atWar(G, sb.occ, o)) {
                clear = true;
            }
            if (clear) {
                sb.occ = -1;
                dirtySub(G, sb.id);
            }
        });
        checkIdle(G);

        // ИИ решает раз в два месяца, дипломатия раз в год, но в разные месяцы
        const order = shuffle(G.nations.filter(function (n) { return n.alive && n.id !== G.player; }).map(function (n) { return n.id; }));
        order.forEach(function (id) {
            if (!G.nations[id].alive) {
                return;
            }
            if (id % 12 === G.month) {
                aiDiplomacy(G, id);
            }
            if ((id + G.month) % 2 === 0) {
                aiEconomy(G, id);
            }
            if (id !== G.player && (id + G.month) % 3 === 0) {
                aiNavy(G, id);
            }
            if ((id + G.month) % 4 === 1) {
                aiMilitary(G, id);
            }
        });
    }

    // Правители стареют, умирают, в республиках выборы
    function rulersTick(G) {
        G.nations.forEach(function (n) {
            if (!n.alive) {
                return;
            }
            if (!n.ruler) {
                n.ruler = makeRuler(G, n, Math.random);
                return;
            }
            const age = G.year - n.ruler.born;
            const chance = age < 45 ? 0.006 : (age - 40) * 0.007;
            const watch = n.id === G.player || (G.player >= 0 && (atWar(G, n.id, G.player) || allied(G, n.id, G.player)));
            const old = n.ruler;
            const title = RULER_TITLE[n.gov];
            if (Math.random() < chance) {
                n.ruler = makeRuler(G, n, Math.random, n.gov === "republic" ? 35 : 16, n.gov === "republic" ? 60 : 40);
                if (n.gov !== "republic") {
                    n.stability = Math.max(0, n.stability - (n.gov === "tribes" ? 8 : 5));
                }
                const how = age >= 60 ? pickR(DEATH_OLD) : pickR(DEATH_TRAGIC);
                addLog(G, n.name + ": " + title.toLowerCase() + " " + old.name + " " + how + " в " + age + " " + plural(age, "год", "года", "лет") + ". Теперь правит " + n.ruler.name + ".", "ruler", [n.id]);
                G.events.push({ type: "ruler", nation: n.id });
            } else if (n.gov === "republic" && G.year - old.since >= 8) {
                n.ruler = makeRuler(G, n, Math.random, 35, 60);
                addLog(G, n.name + ": выборы. Новый консул: " + n.ruler.name + ".", "ruler", [n.id]);
                G.events.push({ type: "ruler", nation: n.id });
            }
        });
    }

    // Пропустить год целиком (для проверок и быстрой игры без экрана)
    function simulateYear(G) {
        for (let i = 0; i < 360 && !G.ended; i++) {
            advanceDay(G);
        }
        G.events.length = 0;
    }

    function logBattle(G, res) {
        if (!res || !res.ok || res.kind !== "battle") {
            return;
        }
        const P = G.provinces;
        const A = G.nations[res.attacker];
        const t = P[res.to];
        const defName = res.defender >= 0 ? G.nations[res.defender].name : "вольные племена";
        const about = [res.attacker, res.defender];
        if (res.won) {
            addLog(G, A.name + " берёт " + t.name + " (" + defName + ").", res.defender >= 0 ? "war" : "expand", about);
        } else if (res.defender >= 0) {
            addLog(G, defName + " отбивает атаку на " + t.name + " (напала " + A.name + ").", "war", about);
        }
    }

    /* =====================================================
       КОНЕЦ ГОДА
       ===================================================== */

    // Страны с берегом заселяют вольные острова за морем
    function colonizeIslands(G) {
        const P = G.provinces;
        const zonesOf = {};
        G.seas.forEach(function (sea, z) {
            sea.coast.forEach(function (pid) {
                (zonesOf[pid] = zonesOf[pid] || []).push(z);
            });
        });
        const snb = seaNeighbors(G);
        P.forEach(function (p) {
            if (p.owner >= 0 || !p.coastal || Math.random() > 0.22) {
                return;
            }
            if (!p.nb.every(function (q) { return P[q].owner < 0; })) {
                return;
            }
            const near = new Set();
            (zonesOf[p.id] || []).forEach(function (z) {
                near.add(z);
                snb[z].forEach(function (y) { near.add(y); });
            });
            const cands = G.nations.filter(function (n) {
                return n.alive && n.id !== G.player && n.gold >= 60 && ownedBy(G, n.id).some(function (q) {
                    return q.coastal && (zonesOf[q.id] || []).some(function (z) { return near.has(z); });
                });
            });
            if (!cands.length) {
                return;
            }
            const n = cands[Math.floor(Math.random() * cands.length)];
            n.gold -= 30;
            captureProvince(G, p.id, n.id);
            p.army = Math.max(p.army || 0, 1);
            addLog(G, n.name + " основала поселение на острове: " + p.name + ".", "expand", [n.id]);
        });
    }

    function yearTick(G) {
        const P = G.provinces;
        colonizeIslands(G);

        G.nations.forEach(function (n) {
            if (!n.alive) {
                return;
            }

            // Порядок в стране
            const warsN = enemiesOf(G, n.id).length;
            let ds = warsN ? -Math.min(2, warsN) : 1;
            if (n.gov === "monarchy" || n.gov === "theocracy") {
                ds += 1;
            }
            if (n.focus === "order") {
                ds += 2;
            }
            if (n.ruler && n.ruler.trait === "peacemaker") {
                ds += 1;
            }
            // Слишком большую державу трудно удержать
            const count = ownedBy(G, n.id).length;
            if (count > 10) {
                ds -= Math.ceil((count - 10) / 6);
            }
            n.stability = Math.max(0, Math.min(100, n.stability + ds));

            // Мятеж при низком порядке
            if (n.stability < 25 && Math.random() < (25 - n.stability) / 90) {
                revolt(G, n.id);
            }
        });

        // Отношения меняются сами
        const sizes = {};
        let alive = 0;
        let totalSize = 0;
        G.nations.forEach(function (n) {
            if (n.alive) {
                sizes[n.id] = ownedBy(G, n.id).length;
                alive++;
                totalSize += sizes[n.id];
            }
        });
        const avgSize = totalSize / Math.max(1, alive);
        G.nations.forEach(function (a) {
            if (!a.alive) {
                return;
            }
            G.nations.forEach(function (b) {
                if (!b.alive || a.id >= b.id) {
                    return;
                }
                const k = key(a.id, b.id);
                let r = getRel(G, a.id, b.id);
                if (G.wars[k]) {
                    r -= 2;
                } else if (G.allies[k]) {
                    r += 1;
                } else if (r > 0) {
                    r -= 0.5;
                } else if (r < 0) {
                    r += 0.5;
                }
                if (enemiesOf(G, a.id).some(function (e) { return atWar(G, b.id, e.id); })) {
                    r += 1;
                }
                if (a.gov === b.gov && a.gov === "theocracy") {
                    r += 0.5;
                }
                // Соседи боятся слишком больших держав
                if (sizes[a.id] > avgSize * 2 || sizes[b.id] > avgSize * 2) {
                    r -= 1;
                }
                setRel(G, a.id, b.id, r);
            });
        });

        // Сроки договоров
        Object.keys(G.naps).forEach(function (k) {
            if (G.naps[k] <= G.turn + 1) {
                delete G.naps[k];
            }
        });
        Object.keys(G.truces).forEach(function (k) {
            if (G.truces[k] <= G.turn + 1) {
                delete G.truces[k];
            }
        });

        // Вольные земли понемногу собирают ополчение
        P.forEach(function (p) {
            if (p.owner === -1 && p.army < 1 + p.dev && Math.random() < 0.3) {
                p.army++;
            }
            p.ready = p.army;
        });

        G.turn++;
        G.year++;
        rulersTick(G);

        // Мировой кризис: слишком много войн сразу
        const aliveNow = G.nations.filter(function (n) { return n.alive; }).length;
        const warCount = Object.keys(G.wars).length;
        if (!G.worldCrisis && warCount >= Math.max(4, Math.ceil(aliveNow * 0.5))) {
            G.worldCrisis = 24;
            let hit = 0;
            G.nations.forEach(function (n) {
                if (n.alive && isWeak(G, n.id)) {
                    n.crisis = Math.max(n.crisis, 18);
                    hit++;
                }
            });
            addLog(G, "Мировой кризис: войн так много, что торговля встала. Слабые страны в беде (" + hit + ").", "bad", G.player >= 0 ? [G.player] : []);
            G.events.push({ type: "worldCrisis" });
        }

        // Просьбы, которые уже не к месту, убираем
        G.pending = G.pending.filter(function (r) {
            if (!G.nations[r.from] || !G.nations[r.from].alive) {
                return false;
            }
            if (r.type === "peace") {
                return atWar(G, G.player, r.from);
            }
            if (r.type === "call") {
                return atWar(G, r.from, r.against) && !atWar(G, G.player, r.against);
            }
            if (r.type === "alliance") {
                return !allied(G, G.player, r.from) && !atWar(G, G.player, r.from);
            }
            return true;
        }).slice(-6);

        checkEnd(G);
    }

    function revolt(G, id) {
        const n = G.nations[id];
        const own = ownedBy(G, id).filter(function (p) { return p.id !== n.capital; });
        if (!own.length) {
            return;
        }
        // Мятеж там, где мало войск
        own.sort(function (a, b) { return a.army - b.army; });
        const p = own[Math.floor(Math.random() * Math.min(3, own.length))];
        const rid = G.nations.length;
        const rebel = makeNation(G, rid, p.name, "republic", Math.random);
        rebel.ruler = makeRuler(G, rebel, Math.random, 25, 45);
        rebel.capital = p.id;
        rebel.gold = 20;
        rebel.stability = 55;
        rebel.aggr = 0.5;
        G.nations.push(rebel);
        p.owner = rid;
        p.build = null;
        p.subs.forEach(function (sid) {
            G.geo.subs[sid].occ = -1;
        });
        p.mix = cloneMix(GOV_MIX.republic);
        dirtyRegion(G, p.id);
        p.army = 3 + p.dev * 2;
        p.ready = p.army;
        G.nations.forEach(function (m) {
            if (m.id !== rid) {
                setRel(G, rid, m.id, m.id === id ? -80 : 0);
            }
        });
        startWar(G, rid, id, true);
        n.stability = Math.min(100, n.stability + 10);
        addLog(G, "Мятеж! " + p.name + " отделяется от " + n.name + ": появилась " + rebel.name + ".", "bad", [id, rid]);
    }

    function score(G, id) {
        const own = ownedBy(G, id);
        let dev = 0;
        own.forEach(function (p) {
            dev += p.dev;
        });
        return Math.round(own.length * 5 + dev * 2 + strength(G, id) * 0.5 + Math.max(0, G.nations[id].gold) * 0.1);
    }

    function ranking(G) {
        return G.nations.filter(function (n) { return n.alive; })
            .map(function (n) { return { id: n.id, score: score(G, n.id), provinces: ownedBy(G, n.id).length }; })
            .sort(function (a, b) { return b.score - a.score; });
    }

    function checkEnd(G) {
        if (G.ended) {
            return;
        }
        if (G.player >= 0 && !G.nations[G.player].alive) {
            G.ended = { type: "defeat" };
            return;
        }
        if (G.sandbox) {
            return;
        }
        const total = G.provinces.length;
        if (G.player >= 0 && ownedBy(G, G.player).length >= total * 0.6) {
            G.ended = { type: "victory" };
            return;
        }
        if (!G.century && G.year >= G.startYear + 100) {
            G.century = true;
            G.ended = { type: "century" };
        }
    }

    window.Centuries = {
        SIZES: SIZES,
        SPY_COST: SPY_COST,
        SPY_MONTHS: SPY_MONTHS,
        spy: spy,
        spyLeft: spyLeft,
        spyChance: spyChance,
        COIN: COIN,
        SOLDIERS: SOLDIERS,
        MAX_UNITS: MAX_UNITS,
        TROOPS: TROOPS,
        TROOP_KEYS: TROOP_KEYS,
        money: money,
        mixAtk: mixAtk,
        mixDef: mixDef,
        mixSpeed: mixSpeed,
        counter: counter,
        mainTroop: mainTroop,
        occFrac: occFrac,
        wealthOf: wealthOf,
        farmCost: farmCost,
        buildFarm: buildFarm,
        canStopSub: canStopSub,
        subOwner: subOwner,
        RESOURCES: RESOURCES,
        BUILDS: BUILDS,
        RULER_TITLE: RULER_TITLE,
        TRAITS: TRAITS,
        advanceDay: advanceDay,
        advanceHour: advanceHour,
        supplyInfo: supplyInfo,
        CARGO_PER_SHIP: CARGO_PER_SHIP,
        cargoUnits: cargoUnits,
        cargoSpace: cargoSpace,
        boardable: boardable,
        embark: embark,
        disembark: disembark,
        AGENT_COST: AGENT_COST,
        AGENT_MAX: AGENT_MAX,
        agentsOf: agentsOf,
        hireAgent: hireAgent,
        SABOTAGE: SABOTAGE,
        sabotage: sabotage,
        RES_KEYS: RES_KEYS,
        resAccess: resAccess,
        hasRes: hasRes,
        buildCost: buildCost,
        wshipCost: wshipCost,
        tradeRoute: tradeRoute,
        routeCut: routeCut,
        moodTarget: moodTarget,
        civilWar: civilWar,
        musterArmy: musterArmy,
        splitArmy: splitArmy,
        disbandArmy: disbandArmy,
        GEN_COST: GEN_COST,
        GEN_MAX: GEN_MAX,
        GEN_PER_LEVEL: GEN_PER_LEVEL,
        GUARD_COST: GUARD_COST,
        genById: genById,
        genOf: genOf,
        generalsOf: generalsOf,
        freeGenerals: freeGenerals,
        hireGeneral: hireGeneral,
        assignGeneral: assignGeneral,
        unassignGeneral: unassignGeneral,
        newGeneral: newGeneral,
        guardCap: guardCap,
        hireGuard: hireGuard,
        trading: trading,
        tradePartners: tradePartners,
        tradeDealValue: tradeDealValue,
        aiTradeAnswer: aiTradeAnswer,
        makeTrade: makeTrade,
        endTrade: endTrade,
        peacePrice: peacePrice,
        tributeOf: tributeOf,
        peaceWithPayment: peaceWithPayment,
        demandTribute: demandTribute,
        supplyCap: supplyCap,
        supplyDist: supplyDist,
        PORT_COST: PORT_COST,
        TSHIP_COST: TSHIP_COST,
        WSHIP_COST: WSHIP_COST,
        TSHIP_MAX: TSHIP_MAX,
        TSHIP_INCOME: TSHIP_INCOME,
        FLEET_HOP_HOURS: FLEET_HOP_HOURS,
        seaNeighbors: seaNeighbors,
        shipsIn: shipsIn,
        enemyShipsIn: enemyShipsIn,
        blockaded: blockaded,
        landingMult: landingMult,
        buyTradeShip: buyTradeShip,
        buildWarships: buildWarships,
        moveFleet: moveFleet,
        ARMY_PER_HOUR: ARMY_PER_HOUR,
        BUILD_PER_HOUR: BUILD_PER_HOUR,
        simulateYear: simulateYear,
        findPath: findPath,
        orderMarch: orderMarch,
        redirectArmy: redirectArmy,
        daysLeft: daysLeft,
        pathSeaCost: pathSeaCost,
        startBuild: startBuild,
        buildMine: buildMine,
        mineCost: mineCost,
        buildDays: buildDays,
        minesOf: minesOf,
        armyBonus: armyBonus,
        GOVS: GOVS,
        TERRAIN: TERRAIN,
        FOCUS: FOCUS,
        createGame: createGame,
        serialize: serialize,
        deserialize: deserialize,
        getRel: getRel,
        atWar: atWar,
        allied: allied,
        napUntil: napUntil,
        truceUntil: truceUntil,
        enemiesOf: enemiesOf,
        alliesOf: alliesOf,
        ownedBy: ownedBy,
        strength: strength,
        areNeighbors: areNeighbors,
        economy: economy,
        recruitCost: recruitCost,
        developCost: developCost,
        fortCost: fortCost,
        recruit: recruit,
        develop: develop,
        fortify: fortify,
        setFocus: setFocus,
        defenseOf: defenseOf,
        moveOptions: moveOptions,
        seaCost: seaCost,
        attackOdds: attackOdds,
        oddsLabel: oddsLabel,
        moveArmy: moveArmy,
        mergeArmies: mergeArmies,
        logBattle: logBattle,
        canDeclareWar: canDeclareWar,
        declareWar: declareWar,
        makePeace: makePeace,
        aiPeaceAnswer: aiPeaceAnswer,
        aiAllianceAnswer: aiAllianceAnswer,
        aiNapAnswer: aiNapAnswer,
        makeAlliance: makeAlliance,
        breakAlliance: breakAlliance,
        makeNap: makeNap,
        gift: gift,
        warScore: warScore,
        answerRequest: answerRequest,
        endYear: simulateYear,
        addLog: addLog,
        score: score,
        ranking: ranking,
        romanCentury: romanCentury
    };
})();
