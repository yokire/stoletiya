/*
    «СТОЛЕТИЯ» — ЭКРАН ИГРЫ

    Карта, панели и кнопки. Правила игры лежат в centuries-engine.js.
    Сохранение: localStorage, ключ centuriesSave (только в этом браузере).

    Время идёт само: пауза и скорости 1×, 2×, 3×, 5× (пробел ставит паузу).

    Войска:
    - нажмите на значок своего войска (число на карте), чтобы выбрать его;
    - потом нажмите туда, куда идти (на ПК можно и правой кнопкой мыши);
    - войско идёт по карте несколько дней и вступает в бой с врагом.

    Карта: тянуть, чтобы двигать; колесо или два пальца, чтобы приближать.
    Если приблизить сильно, видны города, стены, стройки и рудники.
*/

(function () {
    "use strict";

    const C = window.Centuries;
    const SAVE_KEY = "centuriesSave";
    const MONTHS = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа",
        "сентября", "октября", "ноября", "декабря"];
    // Сколько миллисекунд длятся игровые сутки (24 часа) на каждой скорости.
    // Сколько миллисекунд длятся игровые сутки на каждой скорости.
    // 1× — игровой час идёт 10 минут (сутки 4 часа), 2× — час идёт минуту,
    // 3× — час 10 секунд, 5× — час 1 секунду (сутки 24 секунды)
    const DAY_MS = { 1: 14400000, 2: 1440000, 3: 240000, 5: 24000 };

    const $ = function (id) { return document.getElementById(id); };
    const els = {
        game: $("game"),
        hud: $("hud"),
        hudFlag: $("hudFlag"),
        hudName: $("hudName"),
        hudYear: $("hudYear"),
        hudGold: $("hudGold"),
        hudArmy: $("hudArmy"),
        hudMan: $("hudMan"),
        hudStab: $("hudStab"),
        hudFood: $("hudFood"),
        hudCrisis: $("hudCrisis"),
        pause: $("pauseBtn"),
        menuButton: $("gameMenuButton"),
        mapWrap: $("mapWrap"),
        canvas: $("mapCanvas"),
        hint: $("mapHint"),
        side: $("side"),
        sideTitle: $("sideTitle"),
        sideBody: $("sideBody"),
        sideClose: $("sideClose"),
        overlay: $("overlay"),
        dialog: $("dialog"),
        toast: $("toast")
    };

    let G = null;
    let mode = "none"; // none | pick | play
    let selected = -1;      // выбранная область (подсветка)
    let selectedSub = -1;   // выбранная мелкая провинция
    let sel = null;         // выбранное войско: {kind: "garrison", pid, count} или {kind: "army", id}
    let sidePanel = null;
    const nationTab = {};   // открытый раздел дипломатии у каждой страны
    let recruitSize = 5;    // сколько тысяч воинов нанимать за раз
    let buildView = false;  // раздел «Стройки»: мир тёмный, светятся свои постройки
    let sideArg = -1;
    let pickNation = -1;

    let paused = true;
    let speed = 1;
    let acc = 0;            // сколько миллисекунд прошло внутри текущих суток

    const view = { s: 1, tx: 0, ty: 0 };
    const ctx = els.canvas.getContext("2d");
    let mapCanvas = null;
    let hlCanvas = null;
    let spotCanvas = null;
    let edgeCanvas = null;
    let baseRGB = null;
    let nationLabels = [];
    let tokens = [];
    let fx = [];

    // Подсветка страны в дипломатии: остальные темнеют
    const spot = { nation: -1, painted: -1, alpha: 0, target: 0 };

    // Туман войны: что игрок видит сейчас и что помнит о дальних землях
    let fogEnabled = false;
    let visible = null;     // по областям: 1 видно, 0 в тумане; null, если тумана нет
    let fogCanvas = null;
    let outlineCanvas = null;   // контуры стран и берегов поверх тени
    // Гладкие границы стран и берега (векторы): чёткие при любом приближении
    let borderLines = [];
    let bordersDirty = true;
    let bordersAt = 0;

    // Путь под курсором (ПК)
    let hoverPid = -1;
    let hoverRoute = null;

    /* =====================================================
       МЕЛОЧИ
       ===================================================== */

    function esc(text) {
        return String(text).replace(/[&<>"']/g, function (c) {
            return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
        });
    }

    function hexRgb(hex) {
        const v = parseInt(hex.slice(1), 16);
        return [(v >> 16) & 255, (v >> 8) & 255, v & 255];
    }

    function fmt(n) {
        const r = Math.round(n);
        return String(r).replace(/\B(?=(\d{3})+(?!\d))/g, " ");
    }

    // Деньги: в казне хранятся крупные суммы
    function money(x) {
        return C.money(x);
    }

    function moneyShort(x) {
        const v = Math.round(x * C.COIN);
        if (Math.abs(v) >= 1000000) {
            return (Math.round(v / 100000) / 10).toString().replace(".", ",") + " млн";
        }
        if (Math.abs(v) >= 10000) {
            return Math.round(v / 1000) + " тыс.";
        }
        return fmt(v);
    }

    // Воины: в одном отряде тысяча человек
    function men(units) {
        return fmt(Math.round(units * C.SOLDIERS)) + " воинов";
    }

    // Коротко для значков на карте: 4к, 120к, 1,2м
    function menShort(units) {
        const v = units * C.SOLDIERS;
        if (v >= 1000000) {
            return (Math.round(v / 100000) / 10).toString().replace(".", ",") + "м";
        }
        if (v >= 1000) {
            return Math.round(v / 1000) + "к";
        }
        return String(v);
    }

    // Население показываем в живых людях: одна единица в расчётах — сто человек
    function people(x) {
        x *= 100;
        if (x >= 1000000) {
            return (Math.round(x / 100000) / 10).toString().replace(".", ",") + " млн";
        }
        if (x >= 1000) {
            return Math.round(x / 1000) + " тыс.";
        }
        return fmt(x);
    }

    function signedMoney(x) {
        return (x >= 0 ? "+" : "−") + moneyShort(Math.abs(x));
    }

    function signed(n) {
        const r = Math.round(n * 10) / 10;
        return (r >= 0 ? "+" : "−") + Math.abs(r);
    }

    function plural(n, one, few, many) {
        const a = Math.abs(n) % 100;
        const b = a % 10;
        if (a > 10 && a < 20) {
            return many;
        }
        if (b === 1) {
            return one;
        }
        if (b >= 2 && b <= 4) {
            return few;
        }
        return many;
    }

    function daysText(d) {
        if (d >= 60) {
            const m = Math.round(d / 30);
            return m + " " + plural(m, "месяц", "месяца", "месяцев");
        }
        return d + " " + plural(d, "день", "дня", "дней");
    }

    function hourMs() {
        return DAY_MS[speed] / 24;
    }

    // Какая часть текущего часа прошла: идёт плавно, пока время не на паузе
    function hourFraction() {
        return Math.max(0, Math.min(0.999, acc / hourMs()));
    }

    function minuteNow() {
        return Math.floor(hourFraction() * 60);
    }

    function two(n) {
        return (n < 10 ? "0" : "") + n;
    }

    function dateText() {
        return (G.day + 1) + " " + MONTHS[G.month] + " " + G.year + ", " + two(G.hour || 0) + ":" + two(minuteNow());
    }

    // Сколько идти или строить. Пути и стройки в движке считаются в старых «днях»,
    // а по часам войско проходит C.ARMY_PER_HOUR таких дней в час, стройка C.BUILD_PER_HOUR
    function hoursText(h) {
        h = Math.max(1, Math.round(h));
        if (h < 24) {
            return h + " " + plural(h, "час", "часа", "часов");
        }
        const d = Math.round(h / 24);
        return daysText(d);
    }

    function moveText(units) {
        return hoursText(units / C.ARMY_PER_HOUR);
    }

    function buildText(units) {
        return hoursText(units / C.BUILD_PER_HOUR);
    }

    let toastTimer = 0;
    function toast(text) {
        if (mode === "demo" && els.overlay.classList.contains("g-menu-bg") && !/Сохран|Игра|повреж|Песня|Файл/.test(text)) {
            return;
        }
        els.toast.textContent = text;
        els.toast.hidden = false;
        clearTimeout(toastTimer);
        toastTimer = setTimeout(function () {
            els.toast.hidden = true;
        }, 3200);
    }

    function nation(id) {
        return G.nations[id];
    }

    function me() {
        return G.nations[G.player];
    }

    /* =====================================================
       ЗНАЧКИ (линии, без смайликов) И ФЛАГИ
       ===================================================== */

    // Векторные значки 24×24: одни и те же линии в панелях (SVG) и на карте (Path2D)
    const ICON_PATHS = {
        iron: "M3 18l3-8h12l3 8z M8 10l1-4h6l1 4",
        horses: "M7 4v8a5 5 0 0 0 10 0V4 M5 6h4 M15 6h4 M7 9h2 M15 9h2",
        wood: "M12 3l6 8h-3l4 6H5l4-6H6z M12 17v4",
        stone: "M3 19l4-8 3 3 4-7 7 12z",
        gold: "M12 3a9 9 0 1 0 0.01 0z M12 7a5 5 0 1 0 0.01 0z",
        silver: "M4 9a8 3 0 1 0 16 0a8 3 0 1 0-16 0 M4 9v5c0 1.7 3.6 3 8 3s8-1.3 8-3V9",
        diamond: "M6 4h12l4 6-10 11L2 10z M2 10h20 M9 4l3 6 3-6 M12 10v11",
        salt: "M3 19h18l-4-7H7z M9 12l3-5 3 5",
        spices: "M7 20c6 0 11-5 11-12 M18 8c-1-2-3-3-5-2 M18 8l2-4",
        silk: "M6 4h12 M6 20h12 M8 4v16 M16 4v16 M8 8l8 3 M8 13l8 3",
        wine: "M7 3h10l-1 6a4 4 0 0 1-8 0z M12 13v6 M8 21h8",
        furs: "M6 4l3 3h6l3-3v6l2 4-4 2v4H8v-4l-4-2 2-4z",
        fish: "M3 12c4-6 11-6 15 0-4 6-11 6-15 0z M18 12l3-4v8z M8 11h1",
        city: "M3 9l9-5 9 5 M5 9v10 M9 9v10 M15 9v10 M19 9v10 M3 20h18",
        fort: "M5 21V8h2V5h2v3h2V5h2v3h2V5h2v3h2v13z M10 21v-4h4v4",
        farm: "M12 21V9 M12 9c-3 0-4-3-4-6 3 0 4 3 4 6z M12 9c3 0 4-3 4-6-3 0-4 3-4 6z M12 15c-3 0-5-2-5-5 3 0 5 2 5 5z M12 15c3 0 5-2 5-5-3 0-5 2-5 5z",
        mine: "M3 21l10-10 M7 6c4-3 10-3 14 1-4-1-8 0-11 3z",
        anchor: "M12 3a2 2 0 1 0 0.01 0z M12 5v16 M8 9h8 M4 14c0 4 4 7 8 7s8-3 8-7",
        swords: "M4 4l11 11 M20 4L9 15 M13 17l4 4 M11 17l-4 4 M17 13l4 4 M7 13l-4 4",
        ship: "M3 16h18l-3 4H6z M12 3v13 M12 4l6 9h-6",
        spy: "M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z M12 9a3 3 0 1 0 0.01 0z",
        burst: "M12 2l2 6 6-2-3 5 5 3-6 1 1 6-5-4-4 5v-6l-6-1 5-3-3-5 6 2z",
        check: "M5 12l5 5 9-10",
        flag: "M5 21V4 M5 4h12l-3 4 3 4H5",
        warn: "M12 3l10 18H2z M12 10v5 M12 18v.5",
        fire: "M12 3c3 4 6 6 6 11a6 6 0 0 1-12 0c0-3 2-5 3-7 1 2 2 3 3 3 0-3-1-5 0-7z",
        crown: "M3 19h18 M4 17L3 7l5 4 4-6 4 6 5-4-1 10z",
        lyre: "M7 4c-3 4-3 9 0 12h10c3-3 3-8 0-12 M9 7v9 M12 7v9 M15 7v9 M6 19h12",
        coins: "M4 9a8 3 0 1 0 16 0a8 3 0 1 0-16 0 M4 9v5c0 1.7 3.6 3 8 3s8-1.3 8-3V9",
        branch: "M4 20c6-2 10-8 12-16 M8 16c-2-1-3-3-3-5 3 0 4 2 3 5z M12 11c-2-1-3-3-3-5 3 0 4 2 3 5z M14 15c2 0 4-1 5-3-3-1-5 0-5 3z",
        letter: "M3 6h18v12H3z M3 6l9 7 9-7",
        dot: "M12 10a2 2 0 1 0 0.01 0z",
        star: "M12 3l2.6 5.6 6.1.7-4.5 4.2 1.2 6L12 16.6 6.6 19.5l1.2-6L3.3 9.3l6.1-.7z",
        tent: "M3 20L12 4l9 16z M12 4v16 M9 20l3-6 3 6"
    };
    const iconCache = {};

    function ico(k, cls) {
        const d = ICON_PATHS[k] || ICON_PATHS.dot;
        return '<svg class="g-i' + (cls ? " " + cls : "") + '" viewBox="0 0 24 24" aria-hidden="true"><path d="' + d + '"/></svg>';
    }

    function resIco(k) {
        return ico(k, "res-" + (C.RESOURCES[k] ? C.RESOURCES[k].kind : "x"));
    }

    function drawIco(k, x, y, size, color, lw) {
        if (!iconCache[k]) {
            iconCache[k] = new Path2D(ICON_PATHS[k] || ICON_PATHS.dot);
        }
        ctx.save();
        ctx.translate(x - size / 2, y - size / 2);
        ctx.scale(size / 24, size / 24);
        ctx.strokeStyle = color;
        ctx.lineWidth = (lw || 2) * 24 / size;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        ctx.stroke(iconCache[k]);
        ctx.restore();
    }

    // Флаг страны: узор и цвета выводятся из её номера и сида мира, всегда одинаковы
    const FLAG_INKS = ["#f2e6c4", "#1e1a16", "#c8a032", "#8e1f1f", "#1f3f7a", "#2f6b3a", "#ffffff", "#5a2a6e"];
    const flagCache = {};

    function flagHash(id, k) {
        let h = (G ? G.seed : 1) * 31 + id * 977 + k * 7919;
        h = ((h >>> 16) ^ h) * 0x45d9f3b;
        h = ((h >>> 16) ^ h) * 0x45d9f3b;
        h = (h >>> 16) ^ h;
        return Math.abs(h);
    }

    function luma(c) {
        const v = hexRgb(c);
        return v[0] * 0.3 + v[1] * 0.59 + v[2] * 0.11;
    }

    // Флаг в единицах 30×20: список фигур
    function flagShapes(id) {
        const key = (G ? G.seed : 0) + ":" + id;
        if (flagCache[key]) {
            return flagCache[key];
        }
        let shapes;
        if (id < 0 || !nation(id)) {
            // Вольные племена: некрашеная шкура, простая полоса-зигзаг и перо
            shapes = [
                { t: "rect", x: 0, y: 0, w: 30, h: 20, f: "#cdb88a" },
                { t: "poly", p: [0, 9, 5, 6, 10, 9, 15, 6, 20, 9, 25, 6, 30, 9, 30, 12, 25, 9, 20, 12, 15, 9, 10, 12, 5, 9, 0, 12], f: "#6b4a2b" },
                { t: "poly", p: [22, 3, 25, 2, 23, 6], f: "#8e3b22" }
            ];
            flagCache[key] = shapes;
            return shapes;
        }
        const base = nation(id).color;
        const inks = FLAG_INKS.filter(function (c) { return Math.abs(luma(c) - luma(base)) > 60; });
        const c2 = inks[flagHash(id, 1) % inks.length] || "#f2e6c4";
        const inks3 = inks.filter(function (c) { return c !== c2; });
        const c3 = inks3[flagHash(id, 2) % inks3.length] || "#1e1a16";
        const pat = flagHash(id, 3) % 10;
        shapes = [{ t: "rect", x: 0, y: 0, w: 30, h: 20, f: base }];
        if (pat === 0) {
            shapes.push({ t: "rect", x: 0, y: 10, w: 30, h: 10, f: c2 });
        } else if (pat === 1) {
            shapes.push({ t: "rect", x: 0, y: 0, w: 10, h: 20, f: c2 }, { t: "rect", x: 20, y: 0, w: 10, h: 20, f: c2 });
        } else if (pat === 2) {
            shapes.push({ t: "rect", x: 0, y: 6.5, w: 30, h: 7, f: c2 });
        } else if (pat === 3) {
            shapes.push({ t: "rect", x: 8, y: 0, w: 4, h: 20, f: c2 }, { t: "rect", x: 0, y: 8, w: 30, h: 4, f: c2 });
        } else if (pat === 4) {
            shapes.push({ t: "poly", p: [0, 0, 3, 0, 30, 17, 30, 20, 27, 20, 0, 3], f: c2 }, { t: "poly", p: [30, 0, 30, 3, 3, 20, 0, 20, 0, 17, 27, 0], f: c2 });
        } else if (pat === 5) {
            shapes.push({ t: "poly", p: [0, 0, 13, 10, 0, 20], f: c2 });
        } else if (pat === 6) {
            shapes.push({ t: "rect", x: 0, y: 0, w: 13, h: 10, f: c2 });
        } else if (pat === 7) {
            shapes.push({ t: "poly", p: [0, 20, 30, 0, 30, 20], f: c2 });
        } else if (pat === 8) {
            shapes.push({ t: "rect", x: 0, y: 0, w: 30, h: 20, f: c2 }, { t: "rect", x: 2.5, y: 2.5, w: 25, h: 15, f: base });
        } else {
            shapes.push({ t: "rect", x: 0, y: 0, w: 15, h: 10, f: c2 }, { t: "rect", x: 15, y: 10, w: 15, h: 10, f: c2 });
        }
        // Знак: круг, звезда, ромб, полумесяц или ничего
        const em = flagHash(id, 4) % 6;
        const ex = pat === 5 ? 5 : pat === 6 ? 6.5 : 15;
        const ey = pat === 6 ? 5 : 10;
        const er = pat === 6 ? 3 : 4;
        if (em === 1) {
            shapes.push({ t: "circle", x: ex, y: ey, r: er, f: c3 });
        } else if (em === 2) {
            const pts = [];
            for (let i = 0; i < 10; i++) {
                const a = -Math.PI / 2 + i * Math.PI / 5;
                const rr = i % 2 ? er * 0.45 : er * 1.05;
                pts.push(ex + Math.cos(a) * rr, ey + Math.sin(a) * rr);
            }
            shapes.push({ t: "poly", p: pts, f: c3 });
        } else if (em === 3) {
            shapes.push({ t: "poly", p: [ex, ey - er, ex + er * 0.8, ey, ex, ey + er, ex - er * 0.8, ey], f: c3 });
        } else if (em === 4) {
            shapes.push({ t: "circle", x: ex, y: ey, r: er, f: c3 }, { t: "circle", x: ex + er * 0.45, y: ey - er * 0.15, r: er * 0.8, f: pat === 2 || pat === 3 ? c2 : base });
        }
        flagCache[key] = shapes;
        return shapes;
    }

    function flagSvg(id, w, h, cls) {
        let s = '<svg class="g-flag-svg' + (cls ? " " + cls : "") + '" viewBox="0 0 30 20" width="' + w + '" height="' + h + '" aria-hidden="true">';
        flagShapes(id).forEach(function (sh) {
            if (sh.t === "rect") {
                s += '<rect x="' + sh.x + '" y="' + sh.y + '" width="' + sh.w + '" height="' + sh.h + '" fill="' + sh.f + '"/>';
            } else if (sh.t === "circle") {
                s += '<circle cx="' + sh.x + '" cy="' + sh.y + '" r="' + sh.r + '" fill="' + sh.f + '"/>';
            } else {
                s += '<polygon points="' + sh.p.join(" ") + '" fill="' + sh.f + '"/>';
            }
        });
        return s + '<rect x="0.3" y="0.3" width="29.4" height="19.4" fill="none" stroke="rgba(0,0,0,0.55)" stroke-width="0.6"/></svg>';
    }

    function drawFlag(id, x, y, w, h) {
        ctx.save();
        ctx.translate(x, y);
        ctx.scale(w / 30, h / 20);
        ctx.beginPath();
        ctx.rect(0, 0, 30, 20);
        ctx.clip();
        flagShapes(id).forEach(function (sh) {
            ctx.fillStyle = sh.f;
            ctx.beginPath();
            if (sh.t === "rect") {
                ctx.rect(sh.x, sh.y, sh.w, sh.h);
            } else if (sh.t === "circle") {
                ctx.arc(sh.x, sh.y, sh.r, 0, Math.PI * 2);
            } else {
                ctx.moveTo(sh.p[0], sh.p[1]);
                for (let i = 2; i < sh.p.length; i += 2) {
                    ctx.lineTo(sh.p[i], sh.p[i + 1]);
                }
                ctx.closePath();
            }
            ctx.fill();
        });
        ctx.restore();
        ctx.strokeStyle = "rgba(25,18,10,0.85)";
        ctx.lineWidth = 1;
        ctx.strokeRect(x, y, w, h);
    }

    function flag(id) {
        return flagSvg(id, 21, 14);
    }

    // Шапка панели: флаг, имя, подпись
    function panelHead(id, title, sub, right) {
        return '<div class="g-head">' + flagSvg(id, 48, 32, "big") + '<div class="g-head-txt"><b>' + esc(title) + "</b>" +
            (sub ? "<small>" + sub + "</small>" : "") + "</div>" + (right || "") + "</div>";
    }

    // Плитки с главными числами
    function tiles(list) {
        return '<div class="g-tiles">' + list.filter(Boolean).map(function (t) {
            return '<div class="g-tile' + (t[2] ? " " + t[2] : "") + '"><small>' + t[0] + "</small><b>" + t[1] + "</b></div>";
        }).join("") + "</div>";
    }

    function card(title, body, cls) {
        if (!body) {
            return "";
        }
        return '<section class="g-card' + (cls ? " " + cls : "") + '">' + (title ? '<div class="g-card-h">' + title + "</div>" : "") + body + "</section>";
    }

    function nameOf(id) {
        return id >= 0 ? nation(id).name : "Вольные земли";
    }

    function fleetById(id) {
        return (G.fleets || []).filter(function (f) { return f.id === id; })[0] || null;
    }

    // Море видно, если видно хоть одну область на его берегу
    function seaVisible(z) {
        return !visible || G.seas[z].coast.some(function (pid) { return visible[pid]; });
    }

    // Точка порта на берегу и направление в открытое море
    function portSpot(p) {
        if (p.portPt) {
            return p.portPt;
        }
        const S = G.geo.subs;
        const z = G.seas[p.sea[0]];
        let best = S[p.city];
        let bd = Infinity;
        p.subs.forEach(function (sid) {
            const sb = S[sid];
            if (!sb.coastal) {
                return;
            }
            const d = Math.hypot(sb.x - z.x, sb.y - z.y);
            if (d < bd) {
                bd = d;
                best = sb;
            }
        });
        let dx = z.x - best.x;
        let dy = z.y - best.y;
        const len = Math.hypot(dx, dy) || 1;
        dx /= len;
        dy /= len;
        p.portPt = { x: best.x, y: best.y, dx: dx, dy: dy, reach: Math.min(55, len * 0.6) };
        return p.portPt;
    }

    // Где флот на карте: в центре моря или на пути в соседнее
    function fleetPos(f) {
        const A = G.seas[f.sea];
        const k = (f.owner * 37) % 5;
        const ox = (k - 2) * 9;
        const oy = ((f.owner * 13) % 3 - 1) * 7;
        if (!f.path.length) {
            return [A.x + ox, A.y + oy];
        }
        const B = G.seas[f.path[0]];
        const t = Math.min(1, (f.prog + hourFraction()) / C.FLEET_HOP_HOURS);
        return [A.x + (B.x - A.x) * t + ox, A.y + (B.y - A.y) * t + oy];
    }

    // Кораблик: корпус и парус. war: военный (с флажком цвета страны)
    function drawShip(x, y, k, sail, war) {
        ctx.save();
        ctx.translate(x, y);
        ctx.scale(k, k);
        ctx.fillStyle = war ? "#3b2a1e" : "#7a5332";
        ctx.beginPath();
        ctx.moveTo(-8, 1);
        ctx.lineTo(8, 1);
        ctx.lineTo(5, 5);
        ctx.lineTo(-5, 5);
        ctx.closePath();
        ctx.fill();
        ctx.strokeStyle = "#2a1d12";
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(0, 1);
        ctx.lineTo(0, -10);
        ctx.stroke();
        ctx.fillStyle = sail;
        ctx.beginPath();
        ctx.moveTo(1, -9);
        ctx.lineTo(7, -1);
        ctx.lineTo(1, -1);
        ctx.closePath();
        ctx.fill();
        ctx.beginPath();
        ctx.moveTo(-1, -8);
        ctx.lineTo(-6, -1);
        ctx.lineTo(-1, -1);
        ctx.closePath();
        ctx.fill();
        if (war) {
            ctx.fillStyle = "#c0392b";
            ctx.fillRect(0, -13, 5, 3);
        }
        ctx.restore();
    }

    function armyById(id) {
        return G.armies.filter(function (a) { return a.id === id; })[0] || null;
    }

    // Телефон стоя: панель снизу. Телефон лёжа (низкий экран): панель справа, как на компьютере
    function isPhone() {
        const r = els.mapWrap.getBoundingClientRect();
        return r.width < 760 && !(window.innerWidth > window.innerHeight && window.innerHeight < 520);
    }

    /* =====================================================
       ПАРАМЕТРЫ И ЗВУК
       ===================================================== */

    const SETTINGS_KEY = "centuriesSettings";
    const settings = { sound: true, volume: 0.5, quality: "high", contours: false, music: true, musicVolume: 0.45, peaceVolume: 0.8, warVolume: 1, songStart: 0, paper: true };
    try {
        Object.assign(settings, JSON.parse(localStorage.getItem(SETTINGS_KEY) || "{}"));
    } catch (e) {}

    function saveSettings() {
        try {
            localStorage.setItem(SETTINGS_KEY, JSON.stringify(settings));
        } catch (e) {}
    }

    // Разрешение карты: высокое — как у экрана, среднее и низкое — быстрее на слабых устройствах
    function dprNow() {
        const d = window.devicePixelRatio || 1;
        if (settings.quality === "low") {
            return 1;
        }
        if (settings.quality === "medium") {
            return Math.min(1.5, d);
        }
        return d;
    }

    // Звуки рисуются прямо в браузере (Web Audio), файлы не нужны
    let audio = null;
    function sfx(kind) {
        if (!settings.sound || settings.volume <= 0) {
            return;
        }
        try {
            audio = audio || new (window.AudioContext || window.webkitAudioContext)();
            if (audio.state === "suspended") {
                audio.resume();
            }
            const t0 = audio.currentTime;
            const out = audio.createGain();
            out.gain.value = settings.volume * 0.5;
            out.connect(audio.destination);
            const tone = function (freq, start, dur, type, vol) {
                const o = audio.createOscillator();
                const g = audio.createGain();
                o.type = type || "sine";
                o.frequency.setValueAtTime(freq, t0 + start);
                g.gain.setValueAtTime(0.0001, t0 + start);
                g.gain.exponentialRampToValueAtTime(vol || 0.4, t0 + start + 0.01);
                g.gain.exponentialRampToValueAtTime(0.0001, t0 + start + dur);
                o.connect(g);
                g.connect(out);
                o.start(t0 + start);
                o.stop(t0 + start + dur + 0.05);
            };
            const noise = function (start, dur, vol, freq) {
                const len = Math.floor(audio.sampleRate * dur);
                const buf = audio.createBuffer(1, len, audio.sampleRate);
                const d = buf.getChannelData(0);
                for (let i = 0; i < len; i++) {
                    d[i] = (Math.random() * 2 - 1) * (1 - i / len);
                }
                const src = audio.createBufferSource();
                src.buffer = buf;
                const f = audio.createBiquadFilter();
                f.type = "bandpass";
                f.frequency.value = freq || 1200;
                const g = audio.createGain();
                g.gain.value = vol;
                src.connect(f);
                f.connect(g);
                g.connect(out);
                src.start(t0 + start);
            };
            if (kind === "click") {
                tone(880, 0, 0.06, "triangle", 0.15);
            } else if (kind === "battle") {
                noise(0, 0.25, 0.8, 900);
                noise(0.12, 0.2, 0.6, 2400);
                tone(120, 0, 0.3, "sawtooth", 0.2);
            } else if (kind === "build") {
                tone(523, 0, 0.18, "sine", 0.3);
                tone(784, 0.12, 0.3, "sine", 0.3);
            } else if (kind === "alert") {
                tone(330, 0, 0.25, "square", 0.15);
                tone(247, 0.22, 0.35, "square", 0.15);
            } else if (kind === "coin") {
                tone(1175, 0, 0.08, "triangle", 0.2);
                tone(1568, 0.06, 0.15, "triangle", 0.2);
            }
        } catch (e) {}
    }

    /* ---------- Музыка: своя эпическая тема, сочиняется прямо в браузере ---------- */
    // Ре минор, 76 ударов в минуту. Аккорды по 2 такта: Dm — B♭ — F — C — Dm — B♭ — Gm — A.
    // Струнные тянут аккорды, большие барабаны бьют ритм, медь ведёт мелодию, хор поёт сверху.
    // На войне барабаны бьют чаще и громче
    const MUSIC_BPM = 76;
    const MUSIC_BEATS = 64;
    const CHORDS = [
        [38, [62, 65, 69]], [34, [58, 62, 65]], [41, [60, 65, 69]], [36, [60, 64, 67]],
        [38, [62, 65, 69]], [34, [58, 62, 65]], [43, [58, 62, 67]], [45, [61, 64, 69]]
    ];
    const MELODY = [
        [16, 69, 1.5], [17.5, 72, 0.5], [18, 74, 2], [20, 72, 1], [21, 69, 1], [22, 65, 2],
        [24, 67, 1.5], [25.5, 69, 0.5], [26, 72, 2], [28, 67, 2], [30, 64, 2],
        [32, 69, 1.5], [33.5, 74, 0.5], [34, 77, 2], [36, 76, 1], [37, 74, 1], [38, 69, 2],
        [40, 70, 1.5], [41.5, 74, 0.5], [42, 77, 2], [44, 74, 2], [46, 70, 2],
        [48, 74, 1], [49, 72, 1], [50, 70, 1], [51, 67, 1], [52, 70, 2], [54, 74, 2],
        [56, 73, 2], [58, 76, 2], [60, 73, 2], [62, 69, 2]
    ];
    const music = { on: false, gain: null, reverb: null, timer: null, next: 0, beat: 0, loops: 0, theme: "peace", out: null, peace: null, war: null };

    // Мирная тема: пианино и скрипка. Фа мажор, 70 ударов в минуту.
    // Аккорды по 2 такта: F — Dm — B♭ — C — F — Am — B♭ — C
    const PEACE_BPM = 70;
    const PEACE_CHORDS = [
        [41, [65, 69, 72]], [38, [62, 65, 69]], [34, [62, 65, 70]], [36, [64, 67, 72]],
        [41, [65, 69, 72]], [33, [64, 69, 72]], [34, [62, 65, 70]], [36, [64, 67, 72]]
    ];
    const PEACE_MELODY = [
        [16, 74, 2], [18, 72, 1], [19, 70, 1], [20, 74, 3], [23, 77, 1],
        [24, 76, 2], [26, 74, 1], [27, 72, 1], [28, 67, 3], [31, 72, 1],
        [32, 77, 2], [34, 76, 1], [35, 74, 1], [36, 72, 3], [39, 69, 1],
        [40, 72, 2], [42, 76, 2], [44, 69, 3], [47, 72, 1],
        [48, 74, 2], [50, 72, 1], [51, 70, 1], [52, 74, 2], [54, 77, 2],
        [56, 76, 3], [59, 74, 1], [60, 72, 4]
    ];

    function midiHz(m) {
        return 440 * Math.pow(2, (m - 69) / 12);
    }

    function musicContext() {
        audio = audio || new (window.AudioContext || window.webkitAudioContext)();
        if (!music.gain) {
            music.gain = audio.createGain();
            music.gain.gain.value = settings.musicVolume;
            // Эхо большого зала: свёртка с затухающим шумом
            music.reverb = audio.createConvolver();
            const len = Math.floor(audio.sampleRate * 3.2);
            const buf = audio.createBuffer(2, len, audio.sampleRate);
            for (let ch = 0; ch < 2; ch++) {
                const d = buf.getChannelData(ch);
                for (let i = 0; i < len; i++) {
                    d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 2.6);
                }
            }
            music.reverb.buffer = buf;
            const wet = audio.createGain();
            wet.gain.value = 0.35;
            music.reverb.connect(wet);
            wet.connect(music.gain);
            music.gain.connect(audio.destination);
            music.peace = audio.createGain();
            music.war = audio.createGain();
            music.peace.gain.value = settings.peaceVolume;
            music.war.gain.value = 0.0001;
            music.peace.connect(music.gain);
            music.war.connect(music.gain);
            music.out = music.peace;
        }
        return audio;
    }

    // Голос: несколько расстроенных осцилляторов через фильтр, с плавной атакой
    function voice(t, freq, dur, opt) {
        const ctxA = audio;
        const g = ctxA.createGain();
        const f = ctxA.createBiquadFilter();
        f.type = opt.filter || "lowpass";
        f.frequency.value = opt.cutoff || 1200;
        f.Q.value = opt.q || 0.7;
        const vol = opt.vol || 0.1;
        const att = opt.attack || 0.05;
        const rel = opt.release || 0.4;
        g.gain.setValueAtTime(0.0001, t);
        g.gain.linearRampToValueAtTime(vol, t + att);
        g.gain.setValueAtTime(vol, t + Math.max(att, dur - rel * 0.3));
        g.gain.exponentialRampToValueAtTime(0.0001, t + dur + rel);
        (opt.detune || [0]).forEach(function (dt) {
            const o = ctxA.createOscillator();
            o.type = opt.wave || "sawtooth";
            o.frequency.value = freq;
            o.detune.value = dt;
            if (opt.vibrato) {
                const lfo = ctxA.createOscillator();
                const lg = ctxA.createGain();
                lfo.frequency.value = 5.2;
                lg.gain.value = opt.vibrato;
                lfo.connect(lg);
                lg.connect(o.detune);
                lfo.start(t);
                lfo.stop(t + dur + rel + 0.1);
            }
            o.connect(f);
            o.start(t);
            o.stop(t + dur + rel + 0.1);
        });
        f.connect(g);
        g.connect(music.out);
        g.connect(music.reverb);
        if (opt.sweep) {
            f.frequency.setValueAtTime(opt.cutoff * 0.5, t);
            f.frequency.linearRampToValueAtTime(opt.cutoff * 1.6, t + Math.min(dur, 0.5));
        }
    }

    // Большой барабан: падающий тон и глухой шум
    function drum(t, vol, low) {
        const o = audio.createOscillator();
        const g = audio.createGain();
        o.type = "sine";
        o.frequency.setValueAtTime(low ? 95 : 140, t);
        o.frequency.exponentialRampToValueAtTime(low ? 38 : 60, t + 0.35);
        g.gain.setValueAtTime(vol, t);
        g.gain.exponentialRampToValueAtTime(0.0001, t + 0.7);
        o.connect(g);
        g.connect(music.out);
        g.connect(music.reverb);
        o.start(t);
        o.stop(t + 0.75);
        const len = Math.floor(audio.sampleRate * 0.12);
        const buf = audio.createBuffer(1, len, audio.sampleRate);
        const d = buf.getChannelData(0);
        for (let i = 0; i < len; i++) {
            d[i] = (Math.random() * 2 - 1) * (1 - i / len);
        }
        const n = audio.createBufferSource();
        n.buffer = buf;
        const nf = audio.createBiquadFilter();
        nf.type = "lowpass";
        nf.frequency.value = 900;
        const ng = audio.createGain();
        ng.gain.value = vol * 0.5;
        n.connect(nf);
        nf.connect(ng);
        ng.connect(music.out);
        n.start(t);
    }

    function cymbal(t, dur, vol) {
        const len = Math.floor(audio.sampleRate * dur);
        const buf = audio.createBuffer(1, len, audio.sampleRate);
        const d = buf.getChannelData(0);
        for (let i = 0; i < len; i++) {
            const k = i / len;
            d[i] = (Math.random() * 2 - 1) * (k < 0.85 ? k / 0.85 : (1 - k) / 0.15);
        }
        const n = audio.createBufferSource();
        n.buffer = buf;
        const f = audio.createBiquadFilter();
        f.type = "highpass";
        f.frequency.value = 5000;
        const g = audio.createGain();
        g.gain.value = vol;
        n.connect(f);
        f.connect(g);
        g.connect(music.out);
        g.connect(music.reverb);
        n.start(t);
    }

    // Пианино: удар молоточка и долгое затухание
    function piano(t, freq, vol) {
        const g = audio.createGain();
        const f = audio.createBiquadFilter();
        f.type = "lowpass";
        f.frequency.setValueAtTime(Math.min(6000, freq * 6), t);
        f.frequency.exponentialRampToValueAtTime(Math.max(300, freq * 1.5), t + 1.6);
        g.gain.setValueAtTime(0.0001, t);
        g.gain.linearRampToValueAtTime(vol, t + 0.006);
        g.gain.exponentialRampToValueAtTime(vol * 0.35, t + 0.4);
        g.gain.exponentialRampToValueAtTime(0.0001, t + 2.4);
        [[1, "triangle", 1], [2, "sine", 0.35], [3, "sine", 0.12]].forEach(function (h) {
            const o = audio.createOscillator();
            const og = audio.createGain();
            o.type = h[1];
            o.frequency.value = freq * h[0];
            og.gain.value = h[2];
            o.connect(og);
            og.connect(f);
            o.start(t);
            o.stop(t + 2.5);
        });
        f.connect(g);
        g.connect(music.out);
        g.connect(music.reverb);
    }

    // Скрипка: смычок — плавная атака, яркий тембр и вибрато, которое приходит не сразу
    function violin(t, freq, dur, vol, staccato) {
        const g = audio.createGain();
        const f = audio.createBiquadFilter();
        f.type = "lowpass";
        f.frequency.value = 3200;
        f.Q.value = 1.1;
        const body = audio.createBiquadFilter();
        body.type = "peaking";
        body.frequency.value = 2800;
        body.gain.value = 5;
        const att = staccato ? 0.02 : 0.22;
        const rel = staccato ? 0.08 : 0.5;
        g.gain.setValueAtTime(0.0001, t);
        g.gain.linearRampToValueAtTime(vol, t + att);
        g.gain.setValueAtTime(vol * (staccato ? 0.6 : 0.85), t + Math.max(att, dur * 0.6));
        g.gain.exponentialRampToValueAtTime(0.0001, t + dur + rel);
        [-4, 5].forEach(function (dt) {
            const o = audio.createOscillator();
            o.type = "sawtooth";
            o.frequency.value = freq;
            o.detune.value = dt;
            if (!staccato) {
                const lfo = audio.createOscillator();
                const lg = audio.createGain();
                lfo.frequency.value = 5.6;
                lg.gain.setValueAtTime(0, t);
                lg.gain.linearRampToValueAtTime(16, t + Math.min(0.6, dur));
                lfo.connect(lg);
                lg.connect(o.detune);
                lfo.start(t);
                lfo.stop(t + dur + rel + 0.1);
            }
            o.connect(f);
            o.start(t);
            o.stop(t + dur + rel + 0.1);
        });
        f.connect(body);
        body.connect(g);
        g.connect(music.out);
        g.connect(music.reverb);
    }

    function schedulePeace(b, t) {
        const spb = 60 / PEACE_BPM;
        const bar = Math.floor(b / 4);
        const chord = PEACE_CHORDS[Math.floor(bar / 2) % PEACE_CHORDS.length];
        const tones = chord[1];
        // Пианино: перебор восьмыми — бас, квинта, терция
        const pattern = [chord[0] + 12, tones[2] - 12, tones[1], tones[2] - 12];
        for (let k = 0; k < 2; k++) {
            const m = pattern[(b % 2) * 2 + k];
            piano(t + k * spb / 2, midiHz(m), k === 0 && b % 4 === 0 ? 0.26 : 0.17);
        }
        // Тихие струнные под скрипкой
        if (b % 8 === 0) {
            tones.forEach(function (m) {
                voice(t, midiHz(m - 12), spb * 8, { wave: "sawtooth", detune: [-7, 7], cutoff: 700, vol: 0.018, attack: 1.4, release: 1.6 });
            });
        }
        // Скрипка ведёт мелодию
        PEACE_MELODY.forEach(function (n) {
            if (n[0] >= b && n[0] < b + 1) {
                violin(t + (n[0] - b) * spb, midiHz(n[1]), n[2] * spb * 0.95, 0.12, false);
            }
        });
    }

    function musicAtWar() {
        return Boolean(G && G.player >= 0 && mode === "play" && C.enemiesOf(G, G.player).length);
    }

    // Один удар: ставим в очередь всё, что звучит на этой доле
    function scheduleWar(b, t) {
        const spb = 60 / MUSIC_BPM;
        const war = true;
        const bar = Math.floor(b / 4);
        const inBar = b % 4;
        const chord = CHORDS[Math.floor(bar / 2) % CHORDS.length];
        // Струнные: аккорд на 2 такта
        if (b % 8 === 0) {
            chord[1].forEach(function (m, i) {
                voice(t, midiHz(m - 12), spb * 8, { wave: "sawtooth", detune: [-9, 0, 8], cutoff: 900 + i * 150, vol: 0.035, attack: 0.9, release: 1.4 });
            });
            voice(t, midiHz(chord[0]), spb * 8, { wave: "sawtooth", detune: [-5, 5], cutoff: 400, vol: 0.06, attack: 0.4, release: 1.2 });
        }
        // Бас: удары на первую и третью долю
        if (inBar === 0 || inBar === 2) {
            voice(t, midiHz(chord[0] - 12), spb * 1.6, { wave: "triangle", cutoff: 300, vol: 0.14, attack: 0.02, release: 0.4 });
        }
        // Хор во второй половине темы
        if (b >= 32 && b % 8 === 0) {
            voice(t, midiHz(chord[1][2]), spb * 8, { wave: "triangle", filter: "bandpass", cutoff: 750, q: 1.2, detune: [-6, 6], vol: 0.07, attack: 1.2, release: 1.6, vibrato: 12 });
            voice(t, midiHz(chord[1][1] + 12), spb * 8, { wave: "triangle", filter: "bandpass", cutoff: 1100, q: 1.2, detune: [-6, 6], vol: 0.04, attack: 1.4, release: 1.6, vibrato: 14 });
        }
        // Барабаны: ритм «бум — та-бум бум», к концу каждых 4 тактов дробь
        const drumsOn = b >= 4 || music.loops > 0;
        if (drumsOn) {
            const v = war ? 0.5 : 0.32;
            if (inBar === 0) {
                drum(t, v, true);
            }
            if (inBar === 2) {
                drum(t, v * 0.85, true);
            }
            if (inBar === 1) {
                drum(t + spb * 0.5, v * 0.55, false);
            }
            if (inBar === 3) {
                drum(t, v * 0.6, false);
                if (war) {
                    drum(t + spb * 0.5, v * 0.5, false);
                }
            }
            if (bar % 4 === 3 && inBar >= 2) {
                for (let k = 0; k < (war ? 4 : 2); k++) {
                    drum(t + spb * k / (war ? 4 : 2), v * (0.35 + k * 0.08), false);
                }
            }
            if (war && inBar % 2 === 0) {
                drum(t + spb * 0.25, v * 0.3, false);
            }
        }
        if (b === 0 || (b === 32 && war)) {
            cymbal(t, 2.2, 0.06);
        }
        // Скрипки: быстрое тревожное остинато восьмыми, пианино бьёт низкие октавы
        if (b >= 8) {
            const ost = [chord[1][0], chord[1][2], chord[1][1], chord[1][2]];
            for (let k = 0; k < 2; k++) {
                violin(t + k * spb / 2, midiHz(ost[(b % 2) * 2 + k]), spb * 0.3, 0.04, true);
            }
        }
        if (inBar === 0) {
            piano(t, midiHz(chord[0]), 0.2);
            piano(t, midiHz(chord[0] + 12), 0.14);
        }
        // Медь: мелодия
        MELODY.forEach(function (n) {
            if (n[0] >= b && n[0] < b + 1) {
                const st = t + (n[0] - b) * spb;
                voice(st, midiHz(n[1]), n[2] * spb * 0.95, { wave: "sawtooth", detune: [-7, 7], cutoff: 1500, vol: 0.075, attack: 0.06, release: 0.35, sweep: true, vibrato: 8 });
                voice(st, midiHz(n[1] - 12), n[2] * spb * 0.95, { wave: "square", cutoff: 700, vol: 0.03, attack: 0.08, release: 0.35 });
            }
        });
    }

    // Тема меняется на начале такта: началась война — плавный переход к военной музыке
    function switchTheme(next, at) {
        music.theme = next;
        music.beat = 0;
        music.loops = 0;
        const fadeIn = next === "war" ? music.war : music.peace;
        const fadeOut = next === "war" ? music.peace : music.war;
        const v = next === "war" ? settings.warVolume : settings.peaceVolume;
        fadeOut.gain.cancelScheduledValues(at);
        fadeOut.gain.setTargetAtTime(0.0001, at, 0.8);
        fadeIn.gain.cancelScheduledValues(at);
        fadeIn.gain.setTargetAtTime(Math.max(0.0001, v), at, 0.6);
        if (next === "war") {
            music.out = music.war;
            cymbal(at, 2.5, 0.08);
            music.out = music.peace;
        }
    }

    function musicTick() {
        if (!music.on || !audio) {
            return;
        }
        while (music.next < audio.currentTime + 0.6) {
            const want = musicAtWar() ? "war" : "peace";
            if (want !== music.theme && music.beat % 4 === 0) {
                switchTheme(want, music.next);
            }
            const war = music.theme === "war";
            music.out = war ? music.war : music.peace;
            if (war) {
                scheduleWar(music.beat, music.next);
            } else {
                schedulePeace(music.beat, music.next);
            }
            music.next += 60 / (war ? MUSIC_BPM : PEACE_BPM);
            music.beat++;
            if (music.beat >= MUSIC_BEATS) {
                music.beat = 0;
                music.loops++;
            }
        }
    }

    function startMusic() {
        if (music.on || !settings.music) {
            return;
        }
        try {
            musicContext();
            if (audio.state === "suspended") {
                audio.resume();
            }
            music.on = true;
            music.gain.gain.cancelScheduledValues(audio.currentTime);
            music.gain.gain.setValueAtTime(0.0001, audio.currentTime);
            music.gain.gain.linearRampToValueAtTime(settings.musicVolume, audio.currentTime + 2);
            music.next = audio.currentTime + 0.1;
            music.beat = 0;
            music.theme = musicAtWar() ? "war" : "peace";
            music.peace.gain.setValueAtTime(music.theme === "peace" ? settings.peaceVolume : 0.0001, audio.currentTime);
            music.war.gain.setValueAtTime(music.theme === "war" ? settings.warVolume : 0.0001, audio.currentTime);
            music.timer = setInterval(musicTick, 120);
        } catch (e) {
            music.on = false;
        }
    }

    function stopMusic() {
        if (!music.on) {
            return;
        }
        music.on = false;
        clearInterval(music.timer);
        try {
            music.gain.gain.cancelScheduledValues(audio.currentTime);
            music.gain.gain.setValueAtTime(music.gain.gain.value, audio.currentTime);
            music.gain.gain.linearRampToValueAtTime(0.0001, audio.currentTime + 1);
        } catch (e) {}
    }

    function setThemeVolume(theme, v) {
        if (theme === "war") {
            settings.warVolume = v;
        } else {
            settings.peaceVolume = v;
        }
        if (music.on && audio && music.theme === theme) {
            (theme === "war" ? music.war : music.peace).gain.setTargetAtTime(Math.max(0.0001, v), audio.currentTime, 0.1);
        }
    }

    function setMusicVolume(v) {
        settings.musicVolume = v;
        if (music.gain && audio) {
            music.gain.gain.setTargetAtTime(v, audio.currentTime, 0.1);
        }
    }

    /* ---------- Своя песня для главного меню ---------- */
    // Игрок выбирает аудиофайл со своего устройства. Файл хранится только в этом браузере
    // (IndexedDB) и никуда не отправляется. В главном меню играет он, в игре — музыка игры
    const songEl = new Audio();
    songEl.loop = false;
    // Песня начинается с выбранного места и по кругу возвращается туда же
    songEl.addEventListener("ended", function () {
        songEl.currentTime = songStartAt();
        if (songWanted && settings.music) {
            songEl.play().catch(function () {});
        }
    });

    function songStartAt() {
        const d = songEl.duration;
        const t = Number(settings.songStart) || 0;
        return isFinite(d) && d > 0 && t >= d ? 0 : Math.max(0, t);
    }

    function fmtTime(t) {
        t = Math.max(0, Math.round(t));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    function parseTime(v) {
        v = String(v).trim().replace(",", ".");
        const m = v.match(/^(\d+):(\d{1,2})$/);
        if (m) {
            return Number(m[1]) * 60 + Number(m[2]);
        }
        const n = Number(v);
        return isFinite(n) && n >= 0 ? n : null;
    }
    let menuSong = null;   // { name, url }
    let songWanted = false;

    function songDb(fn) {
        try {
            const req = indexedDB.open("stoletiya", 1);
            req.onupgradeneeded = function () {
                req.result.createObjectStore("files");
            };
            req.onsuccess = function () {
                fn(req.result);
            };
        } catch (e) {}
    }

    function loadMenuSong(done) {
        songDb(function (db) {
            const tx = db.transaction("files", "readonly").objectStore("files").get("menuSong");
            tx.onsuccess = function () {
                const v = tx.result;
                if (v && v.blob) {
                    if (menuSong) {
                        URL.revokeObjectURL(menuSong.url);
                    }
                    menuSong = { name: v.name, url: URL.createObjectURL(v.blob) };
                    songEl.src = menuSong.url;
                }
                if (done) {
                    done();
                }
            };
        });
    }

    function saveMenuSong(file, done) {
        songDb(function (db) {
            const tx = db.transaction("files", "readwrite");
            tx.objectStore("files").put({ name: file.name, blob: file }, "menuSong");
            tx.oncomplete = function () {
                loadMenuSong(done);
            };
        });
    }

    function removeMenuSong(done) {
        songDb(function (db) {
            const tx = db.transaction("files", "readwrite");
            tx.objectStore("files").delete("menuSong");
            tx.oncomplete = function () {
                songEl.pause();
                if (menuSong) {
                    URL.revokeObjectURL(menuSong.url);
                }
                menuSong = null;
                songEl.removeAttribute("src");
                musicDuck(false);
                if (done) {
                    done();
                }
            };
        });
    }

    // Пока играет своя песня, музыка игры молчит
    function musicDuck(on) {
        if (music.gain && audio) {
            music.gain.gain.cancelScheduledValues(audio.currentTime);
            music.gain.gain.setTargetAtTime(on ? 0.0001 : settings.musicVolume, audio.currentTime, 0.4);
        }
    }

    function menuSongEnter() {
        songWanted = true;
        if (!menuSong || !settings.music) {
            return;
        }
        songEl.volume = Math.min(1, settings.musicVolume * 1.6);
        if (songEl.paused) {
            const go = function () {
                try {
                    songEl.currentTime = songStartAt();
                } catch (e) {}
            };
            if (songEl.readyState >= 1) {
                go();
            } else {
                songEl.addEventListener("loadedmetadata", go, { once: true });
            }
        }
        const pr = songEl.play();
        if (pr && pr.then) {
            pr.then(function () {
                musicDuck(true);
            }).catch(function () {});
        }
    }

    function menuSongLeave() {
        songWanted = false;
        if (!songEl.paused) {
            songEl.pause();
        }
        musicDuck(false);
    }

    loadMenuSong();

    // Браузер разрешает звук только после первого нажатия
    document.addEventListener("pointerdown", function () {
        if (settings.music) {
            startMusic();
            if (songWanted && menuSong && songEl.paused) {
                menuSongEnter();
            }
        }
    }, { once: false, capture: true });

    document.addEventListener("visibilitychange", function () {
        if (!audio) {
            return;
        }
        if (document.hidden) {
            audio.suspend();
        } else if (music.on || settings.sound) {
            audio.resume();
        }
    });

    // Щелчок на кнопках
    document.addEventListener("click", function (e) {
        if (e.target.closest && e.target.closest(".g-btn, .g-nav, .g-tab, .g-size-btn, .g-nation-row")) {
            sfx("click");
        }
    }, true);

    /* =====================================================
       СОХРАНЕНИЕ
       ===================================================== */

    let lastSave = 0;
    function save() {
        if (!G || mode !== "play") {
            return;
        }
        lastSave = performance.now();
        try {
            localStorage.setItem(SAVE_KEY, C.serialize(G));
        } catch (e) {
            toast("Не получилось сохранить игру в браузере.");
        }
    }

    function hasSave() {
        try {
            return Boolean(localStorage.getItem(SAVE_KEY));
        } catch (e) {
            return false;
        }
    }

    function loadSave() {
        try {
            const text = localStorage.getItem(SAVE_KEY);
            return text ? C.deserialize(text) : null;
        } catch (e) {
            return null;
        }
    }

    document.addEventListener("visibilitychange", function () {
        if (document.hidden) {
            save();
        }
    });

    // Сохранения в ячейки: пять мест, в каждом страна, дата и сама игра
    const SLOTS = 5;
    function slotKey(i) {
        return "centuriesSlot" + i;
    }

    function slotInfo(i) {
        try {
            const raw = localStorage.getItem(slotKey(i));
            return raw ? JSON.parse(raw) : null;
        } catch (e) {
            return null;
        }
    }

    function saveToSlot(i) {
        if (!G || mode !== "play") {
            return false;
        }
        try {
            localStorage.setItem(slotKey(i), JSON.stringify({
                nation: me().name,
                color: me().color,
                date: (G.day + 1) + " " + MONTHS[G.month] + " " + G.year,
                saved: new Date().toLocaleString("ru-RU"),
                data: C.serialize(G)
            }));
            save();
            return true;
        } catch (e) {
            return false;
        }
    }

    /* =====================================================
       КАРТА: РИСОВАНИЕ
       ===================================================== */

    const TERRAIN_RGB = {
        plains: [222, 212, 166],
        forest: [178, 196, 142],
        hills: [205, 186, 140],
        mountains: [176, 168, 152]
    };

    // Рельеф и море считаем один раз для нового мира
    function prepareBase() {
        const geo = G.geo;
        const W = geo.W;
        const H = geo.H;
        const N = W * H;
        baseRGB = new Uint8ClampedArray(N * 3);
        mapCanvas = document.createElement("canvas");
        mapCanvas.width = W;
        mapCanvas.height = H;
        hlCanvas = document.createElement("canvas");
        hlCanvas.width = W;
        hlCanvas.height = H;
        spotCanvas = document.createElement("canvas");
        spotCanvas.width = W;
        spotCanvas.height = H;
        edgeCanvas = document.createElement("canvas");
        edgeCanvas.width = W;
        edgeCanvas.height = H;
        spot.painted = -1;
        const level = function (i) {
            const e = geo.elev[i] - geo.thr;
            return geo.land[i] ? Math.floor(e * 16) : -100;
        };
        for (let i = 0; i < N; i++) {
            const e = geo.elev[i] - geo.thr;
            let r;
            let g;
            let b;
            // Линии высот, как на контурной карте
            const x = i % W;
            const lv = level(i);
            const contour = settings.contours && ((x + 1 < W && level(i + 1) !== lv) || (i + W < N && level(i + W) !== lv));
            if (geo.land[i]) {
                const t = TERRAIN_RGB[G.provinces[geo.provOf[i]].terrain];
                const shade = Math.max(-0.12, Math.min(0.12, (0.25 - e) * 0.25));
                r = t[0] * (1 + shade);
                g = t[1] * (1 + shade);
                b = t[2] * (1 + shade);
            } else {
                const d = Math.max(0, Math.min(1, -e / 0.3));
                r = 118 - 38 * d;
                g = 170 - 36 * d;
                b = 196 - 24 * d;
            }
            if (contour) {
                const k = geo.land[i] ? 0.86 : 0.93;
                r *= k;
                g *= k;
                b *= k;
            }
            baseRGB[i * 3] = r;
            baseRGB[i * 3 + 1] = g;
            baseRGB[i * 3 + 2] = b;
        }
        mapImage = null;
    }

    let mapImage = null;
    let colorCache = null;

    /* ---------- Туман войны ---------- */

    const UNKNOWN = -2;

    function explored(pid) {
        return isVisible(pid) || G.known[pid] !== UNKNOWN;
    }

    // Знаем ли мы, что творится в стране: видим её земли, союзники или там наши шпионы
    function nationKnown(id) {
        if (!visible || id === G.player || C.allied(G, G.player, id) || C.spyLeft(G, id) > 0) {
            return true;
        }
        return G.provinces.some(function (p) { return p.owner === id && visible[p.id]; });
    }

    function fogActive() {
        return fogEnabled && G && G.player >= 0 && G.nations[G.player] && G.nations[G.player].alive && !G.ended;
    }

    function isVisible(pid) {
        return !visible || visible[pid] === 1;
    }

    // Чей это край на карте: свой и соседний видно как есть, дальний по старым сведениям
    function shownOwner(pid) {
        return isVisible(pid) ? G.provinces[pid].owner : G.known[pid];
    }

    function armyVisible(a) {
        if (!visible || a.owner === G.player) {
            return true;
        }
        const S = G.geo.subs;
        const near = a.path.length && a.edge && a.prog / a.edge > 0.5 ? a.path[0] : a.at;
        return isVisible(S[near].region);
    }

    // Видно свои земли и соседние с ними провинции, земли союзников, страны со шпионами и места, где стоят свои войска
    function computeVisible() {
        const P = G.provinces;
        const S = G.geo.subs;
        const meId = G.player;
        const v = new Uint8Array(P.length);
        const around = function (p) {
            v[p.id] = 1;
            p.nb.forEach(function (q) { v[q] = 1; });
            p.links.forEach(function (l) { v[l.to] = 1; });
        };
        P.forEach(function (p) {
            if (p.owner === meId) {
                around(p);
            } else if (p.owner >= 0 && (C.allied(G, meId, p.owner) || C.spyLeft(G, p.owner) > 0)) {
                v[p.id] = 1;
            }
        });
        G.armies.forEach(function (a) {
            if (a.owner !== meId) {
                return;
            }
            around(P[S[a.at].region]);
            if (a.path.length) {
                around(P[S[a.path[0]].region]);
            }
        });
        return v;
    }

    // Пересчитать туман. Возвращает области, которые надо перерисовать, или true, если всю карту
    function updateFog() {
        const P = G.provinces;
        if (!fogActive()) {
            if (visible) {
                visible = null;
                return true;
            }
            return [];
        }
        if (!G.known || G.known.length !== P.length) {
            // -2: земли, которых ещё никто не видел
            G.known = P.map(function () { return UNKNOWN; });
        }
        const v = computeVisible();
        const changed = [];
        for (let i = 0; i < P.length; i++) {
            if (!visible || v[i] !== visible[i]) {
                changed.push(i);
            }
            if (v[i]) {
                G.known[i] = P[i].owner;
            }
        }
        const first = !visible;
        visible = v;
        if (first || changed.length) {
            paintFog();
        }
        return first ? true : changed;
    }

    // После хода времени или действия: перерисовать области, где туман сдвинулся
    function refreshFog() {
        const ch = updateFog();
        if (ch === true) {
            G.mapDirty = true;
        } else if (ch.length) {
            const set = G.dirtyRegions = G.dirtyRegions || new Set();
            ch.forEach(function (pid) { set.add(pid); });
        }
    }

    function fogHash(x, y) {
        let h = (x * 374761393 + y * 668265263 + (G.seed | 0) * 2246822519) | 0;
        h = Math.imul(h ^ (h >>> 13), 1274126177);
        return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
    }

    function fogNoise(x, y, cell) {
        const gx = Math.floor(x / cell);
        const gy = Math.floor(y / cell);
        let fx = x / cell - gx;
        let fy = y / cell - gy;
        fx = fx * fx * (3 - 2 * fx);
        fy = fy * fy * (3 - 2 * fy);
        const a = fogHash(gx, gy);
        const b = fogHash(gx + 1, gy);
        const c = fogHash(gx, gy + 1);
        const d = fogHash(gx + 1, gy + 1);
        return (a + (b - a) * fx) + ((c + (d - c) * fx) - (a + (b - a) * fx)) * fy;
    }

    // Облака тумана рисуем в малом размере: при растяжении края сами становятся мягкими
    const FOG_K = 4;
    function paintFog() {
        const geo = G.geo;
        const W = geo.W;
        const H = geo.H;
        const fw = Math.ceil(W / FOG_K);
        const fh = Math.ceil(H / FOG_K);
        if (!fogCanvas || fogCanvas.width !== fw || fogCanvas.height !== fh) {
            fogCanvas = document.createElement("canvas");
            fogCanvas.width = fw;
            fogCanvas.height = fh;
        }
        const fctx = fogCanvas.getContext("2d");
        if (!visible) {
            fctx.clearRect(0, 0, fw, fh);
            return;
        }
        const n = fw * fh;
        // 0 видная суша, 1 суша в тумане, 2 море, 3 неизведанная суша
        const st = new Uint8Array(n);
        for (let fy = 0; fy < fh; fy++) {
            const y = Math.min(H - 1, fy * FOG_K + (FOG_K >> 1));
            for (let fx = 0; fx < fw; fx++) {
                const x = Math.min(W - 1, fx * FOG_K + (FOG_K >> 1));
                const p = geo.provOf[y * W + x];
                st[fy * fw + fx] = p < 0 ? 2 : (visible[p] ? 0 : (G.known[p] === UNKNOWN ? 3 : 1));
            }
        }
        // Море у видимых берегов тоже видно, дальше над морем туман
        const dist = new Uint8Array(n).fill(255);
        const queue = new Int32Array(n);
        let head = 0;
        let tail = 0;
        for (let i = 0; i < n; i++) {
            if (st[i] === 0) {
                dist[i] = 0;
                queue[tail++] = i;
            }
        }
        const R = 7;
        while (head < tail) {
            const i = queue[head++];
            const d = dist[i] + 1;
            if (d > R + 3) {
                continue;
            }
            const x = i % fw;
            const nbs = [x > 0 ? i - 1 : -1, x < fw - 1 ? i + 1 : -1, i - fw, i + fw];
            for (let k = 0; k < 4; k++) {
                const q = nbs[k];
                if (q < 0 || q >= n || st[q] !== 2 || dist[q] <= d) {
                    continue;
                }
                dist[q] = d;
                queue[tail++] = q;
            }
        }
        // Море у видимых берегов открыто, остальное море под туманом
        const alpha = new Float32Array(n);
        for (let i = 0; i < n; i++) {
            if (st[i] === 1) {
                alpha[i] = 0.58;
            } else if (st[i] === 3) {
                alpha[i] = 0.7;
            } else if (st[i] === 2 && dist[i] > R) {
                alpha[i] = Math.min(0.5, (dist[i] - R) / 3);
            }
        }
        // Два прохода размытия, чтобы край тумана был мягким
        const tmp = new Float32Array(n);
        for (let pass = 0; pass < 2; pass++) {
            for (let y = 0; y < fh; y++) {
                for (let x = 0; x < fw; x++) {
                    let sum = 0;
                    let cnt = 0;
                    for (let dy = -1; dy <= 1; dy++) {
                        const yy = y + dy;
                        if (yy < 0 || yy >= fh) {
                            continue;
                        }
                        for (let dx = -1; dx <= 1; dx++) {
                            const xx = x + dx;
                            if (xx < 0 || xx >= fw) {
                                continue;
                            }
                            sum += alpha[yy * fw + xx];
                            cnt++;
                        }
                    }
                    tmp[y * fw + x] = sum / cnt;
                }
            }
            alpha.set(tmp);
        }
        const img = fctx.createImageData(fw, fh);
        const d = img.data;
        for (let fy = 0; fy < fh; fy++) {
            for (let fx = 0; fx < fw; fx++) {
                const i = fy * fw + fx;
                const a = alpha[i];
                const j = i * 4;
                if (a <= 0.01) {
                    d[j + 3] = 0;
                    continue;
                }
                const cloud = fogNoise(fx, fy, 14) * 0.65 + fogNoise(fx, fy, 5) * 0.35;
                // Дымка как в Crusader Kings: серо-синяя, приглушает цвета, но рельеф и города видно
                const c = 92 + cloud * 34;
                d[j] = c;
                d[j + 1] = c + 5;
                d[j + 2] = c + 14;
                d[j + 3] = Math.round(255 * Math.min(1, a * (0.9 + cloud * 0.1)));
            }
        }
        fctx.putImageData(img, 0, 0);
        paintOutlines();
    }

    // Контуры в тени: берега и границы стран видно, даже если земли скрыты
    function paintOutlines() {
        const geo = G.geo;
        const W = geo.W;
        const H = geo.H;
        if (!outlineCanvas || outlineCanvas.width !== W || outlineCanvas.height !== H) {
            outlineCanvas = document.createElement("canvas");
            outlineCanvas.width = W;
            outlineCanvas.height = H;
        }
        const octx = outlineCanvas.getContext("2d");
        if (!visible) {
            octx.clearRect(0, 0, W, H);
            return;
        }
        const P = G.provinces;
        const provOf = geo.provOf;
        const img = octx.createImageData(W, H);
        const d = img.data;
        for (let y = 0; y < H; y++) {
            for (let x = 0; x < W; x++) {
                const i = y * W + x;
                const p = provOf[i];
                if (p < 0 || visible[p]) {
                    continue;
                }
                const o = P[p].owner;
                let edge = 0;
                const nbs = [x > 0 ? i - 1 : -1, x < W - 1 ? i + 1 : -1, y > 0 ? i - W : -1, y < H - 1 ? i + W : -1];
                for (let k = 0; k < 4; k++) {
                    const q = nbs[k];
                    if (q < 0) {
                        continue;
                    }
                    const pq = provOf[q];
                    if (pq < 0) {
                        edge = Math.max(edge, 1);
                    } else if (pq !== p && P[pq].owner !== o) {
                        edge = 2;
                    }
                }
                if (edge) {
                    const j = i * 4;
                    // 2 граница страны, 1 берег
                    d[j] = edge === 2 ? 236 : 170;
                    d[j + 1] = edge === 2 ? 226 : 190;
                    d[j + 2] = edge === 2 ? 200 : 215;
                    d[j + 3] = edge === 2 ? 200 : 150;
                }
            }
        }
        octx.putImageData(img, 0, 0);
    }

    // Цвета стран, границы, берега, мелкие провинции и штриховка занятых земель
    function paintRect(x0, y0, x1, y1) {
        const geo = G.geo;
        const W = geo.W;
        const H = geo.H;
        const P = G.provinces;
        const S = geo.subs;
        const mctx = mapCanvas.getContext("2d");
        if (!mapImage) {
            mapImage = mctx.createImageData(W, H);
        }
        x0 = Math.max(0, x0);
        y0 = Math.max(0, y0);
        x1 = Math.min(W - 1, x1);
        y1 = Math.min(H - 1, y1);
        const d = mapImage.data;
        const colors = colorCache;
        const provOf = geo.provOf;
        const subOf = geo.subOf;
        const vis = visible;
        const known = G.known;
        const ownerAt = function (pr) {
            return !vis || vis[pr] ? P[pr].owner : known[pr];
        };
        for (let y = y0; y <= y1; y++) {
            for (let x = x0; x <= x1; x++) {
                const i = y * W + x;
                let r = baseRGB[i * 3];
                let g = baseRGB[i * 3 + 1];
                let b = baseRGB[i * 3 + 2];
                const p = provOf[i];
                if (p >= 0) {
                    const o = ownerAt(p);
                    if (o >= 0) {
                        const c = colors[o];
                        // Цвет страны плотный, чтобы области чётко читались
                        r = r * 0.3 + c[0] * 0.7;
                        g = g * 0.3 + c[1] * 0.7;
                        b = b * 0.3 + c[2] * 0.7;
                    } else if (o === -1) {
                        // Вольные земли: светлая степная охра и редкий крап, как на старых картах
                        r = r * 0.7 + 214 * 0.3;
                        g = g * 0.7 + 196 * 0.3;
                        b = b * 0.7 + 150 * 0.3;
                        if (x % 7 === 0 && (y + (x % 14 === 0 ? 3 : 0)) % 7 === 0) {
                            r *= 0.62;
                            g *= 0.6;
                            b *= 0.55;
                        }
                    }
                    const sb = subOf[i];
                    const occ = sb >= 0 && (!vis || vis[p]) ? S[sb].occ : -1;
                    if (occ >= 0 && ((x + y) >> 2) % 2 === 0) {
                        // Занято врагом: косая штриховка цветом захватчика
                        const c = colors[occ];
                        r = r * 0.3 + c[0] * 0.7;
                        g = g * 0.3 + c[1] * 0.7;
                        b = b * 0.3 + c[2] * 0.7;
                    }
                    let edge = 0;
                    const nbs = [x > 0 ? i - 1 : -1, x < W - 1 ? i + 1 : -1, y > 0 ? i - W : -1, y < H - 1 ? i + W : -1];
                    for (let k = 0; k < 4; k++) {
                        const q = nbs[k];
                        if (q < 0) {
                            continue;
                        }
                        const pq = provOf[q];
                        if (pq < 0) {
                            edge = Math.max(edge, 4);
                        } else if (pq !== p) {
                            edge = Math.max(edge, ownerAt(pq) !== o ? 3 : 2);
                        } else if (subOf[q] !== sb) {
                            edge = Math.max(edge, 1);
                        }
                    }
                    // Границы областей и стран рисуются гладкими линиями поверх, здесь только лёгкая тень
                    if (edge >= 2) {
                        r *= 0.92;
                        g *= 0.92;
                        b *= 0.92;
                    } else if (edge === 1 && settings.contours) {
                        r *= 0.95;
                        g *= 0.95;
                        b *= 0.95;
                    }
                } else {
                    const near = (x > 1 && provOf[i - 2] >= 0) || (x < W - 2 && provOf[i + 2] >= 0) ||
                        (y > 1 && provOf[i - 2 * W] >= 0) || (y < H - 2 && provOf[i + 2 * W] >= 0);
                    if (near) {
                        r += 18;
                        g += 16;
                        b += 10;
                    }
                }
                const j = i * 4;
                d[j] = r;
                d[j + 1] = g;
                d[j + 2] = b;
                d[j + 3] = 255;
            }
        }
        mctx.putImageData(mapImage, 0, 0, x0, y0, x1 - x0 + 1, y1 - y0 + 1);
    }

    function paintMap() {
        bordersDirty = true;
        colorCache = G.nations.map(function (n) { return hexRgb(n.color); });
        updateFog();
        if (!visible) {
            paintFog();
        }
        paintRect(0, 0, G.geo.W - 1, G.geo.H - 1);
        computeNationLabels();
        spot.painted = -1;
        if (spot.nation >= 0) {
            paintSpot(spot.nation);
        }
        G.mapDirty = false;
        G.dirtySubs = null;
        G.dirtyRegions = null;
    }

    // Перерисовать только то, что изменилось (занятые деревни, взятые области)
    function paintDirty() {
        if (G.mapDirty) {
            paintMap();
            return;
        }
        const S = G.geo.subs;
        let regions = false;
        if (G.nations.length !== colorCache.length) {
            colorCache = G.nations.map(function (n) { return hexRgb(n.color); });
        }
        if (G.dirtyRegions && G.dirtyRegions.size) {
            G.dirtyRegions.forEach(function (pid) {
                const p = G.provinces[pid];
                let x0 = Infinity;
                let y0 = Infinity;
                let x1 = 0;
                let y1 = 0;
                p.subs.forEach(function (sid) {
                    const sb = S[sid];
                    x0 = Math.min(x0, sb.bx0);
                    y0 = Math.min(y0, sb.by0);
                    x1 = Math.max(x1, sb.bx1);
                    y1 = Math.max(y1, sb.by1);
                });
                paintRect(x0 - 2, y0 - 2, x1 + 2, y1 + 2);
            });
            regions = true;
        }
        if (G.dirtySubs && G.dirtySubs.size) {
            G.dirtySubs.forEach(function (sid) {
                const sb = S[sid];
                paintRect(sb.bx0 - 1, sb.by0 - 1, sb.bx1 + 1, sb.by1 + 1);
            });
        }
        G.dirtySubs = null;
        G.dirtyRegions = null;
        if (regions) {
            bordersDirty = true;
            computeNationLabels();
            if (spot.nation >= 0) {
                paintSpot(spot.nation);
            }
        }
        draw();
    }

    // Тень на всём, кроме выбранной страны, и светлая кайма по её границе
    function paintSpot(id) {
        const geo = G.geo;
        const W = geo.W;
        const H = geo.H;
        const N = W * H;
        const P = G.provinces;
        const sctx = spotCanvas.getContext("2d");
        const ectx = edgeCanvas.getContext("2d");
        const simg = sctx.createImageData(W, H);
        const eimg = ectx.createImageData(W, H);
        const sd = simg.data;
        const ed = eimg.data;
        const provOf = geo.provOf;
        const mine = function (i) {
            const p = provOf[i];
            return p >= 0 && shownOwner(p) === id;
        };
        for (let i = 0; i < N; i++) {
            const j = i * 4;
            if (mine(i)) {
                const x = i % W;
                const y = (i - x) / W;
                const border = (x > 0 && !mine(i - 1)) || (x < W - 1 && !mine(i + 1)) ||
                    (y > 0 && !mine(i - W)) || (y < H - 1 && !mine(i + W));
                if (border) {
                    ed[j] = 255;
                    ed[j + 1] = 228;
                    ed[j + 2] = 150;
                    ed[j + 3] = 255;
                }
            } else {
                sd[j] = 6;
                sd[j + 1] = 10;
                sd[j + 2] = 22;
                sd[j + 3] = 175;
            }
        }
        sctx.putImageData(simg, 0, 0);
        ectx.putImageData(eimg, 0, 0);
        spot.painted = id;
    }

    function setSpot(id) {
        if (id === spot.nation) {
            return;
        }
        spot.nation = id;
        if (id >= 0) {
            if (spot.painted !== id) {
                paintSpot(id);
            }
            spot.alpha = Math.min(spot.alpha, 0.25);
            spot.target = 1;
        } else {
            spot.target = 0;
        }
        draw();
    }

    function computeNationLabels() {
        const sums = {};
        G.provinces.forEach(function (p) {
            const o = shownOwner(p.id);
            if (o < 0) {
                return;
            }
            const s = sums[o] || (sums[o] = { x: 0, y: 0, w: 0, list: [] });
            s.x += p.x * p.cells;
            s.y += p.y * p.cells;
            s.w += p.cells;
            s.list.push(p);
        });
        nationLabels = Object.keys(sums).map(function (id) {
            const s = sums[id];
            let x = s.x / s.w;
            let y = s.y / s.w;
            const geo = G.geo;
            const ci = Math.round(y) * geo.W + Math.round(x);
            const pc = geo.provOf[ci];
            if (pc < 0 || shownOwner(pc) !== Number(id)) {
                const big = s.list.sort(function (a, b) { return b.cells - a.cells; })[0];
                x = big.x;
                y = big.y - 8;
            }
            return { id: Number(id), x: x, y: y, size: Math.max(9, Math.min(34, Math.sqrt(s.w) * 0.12)) };
        });
    }

    // Подсветка выбранной провинции и войска
    function paintHighlight() {
        const geo = G.geo;
        const hctx = hlCanvas.getContext("2d");
        const img = hctx.createImageData(geo.W, geo.H);
        const d = img.data;
        function fill(pid, rgb, a) {
            for (let j = geo.offsets[pid]; j < geo.offsets[pid + 1]; j++) {
                const k = geo.cellList[j] * 4;
                d[k] = rgb[0];
                d[k + 1] = rgb[1];
                d[k + 2] = rgb[2];
                d[k + 3] = a;
            }
        }
        function fillSub(sid, rgb, a) {
            for (let j = geo.subOffsets[sid]; j < geo.subOffsets[sid + 1]; j++) {
                const k = geo.subCells[j] * 4;
                d[k] = rgb[0];
                d[k + 1] = rgb[1];
                d[k + 2] = rgb[2];
                d[k + 3] = a;
            }
        }
        if (selected >= 0) {
            fill(selected, [255, 255, 255], 55);
            if (selectedSub >= 0) {
                fillSub(selectedSub, [255, 255, 255], 95);
            }
        }
        selPids().forEach(function (pid) {
            fill(pid, [255, 255, 255], 110);
        });
        hctx.putImageData(img, 0, 0);
        draw();
    }

    let needDraw = false;
    function draw() {
        needDraw = true;
    }

    function roundRect(x, y, w, h, r) {
        ctx.beginPath();
        ctx.moveTo(x + r, y);
        ctx.arcTo(x + w, y, x + w, y + h, r);
        ctx.arcTo(x + w, y + h, x, y + h, r);
        ctx.arcTo(x, y + h, x, y, r);
        ctx.arcTo(x, y, x + w, y, r);
        ctx.closePath();
    }

    function toScreen(x, y) {
        return [x * view.s + view.tx, y * view.s + view.ty];
    }

    // Где сейчас войско (между двумя провинциями)
    function armyPos(a) {
        const S = G.geo.subs;
        const A = S[a.at];
        const B = a.path.length ? S[a.path[0]] : A;
        // Доля пути по текущему отрезку, с учётом часов внутри суток: войско идёт плавно
        const t = a.edge && a.path.length ? Math.min(1, (a.prog + hourFraction() * C.ARMY_PER_HOUR) / a.edge) : 0;
        if (a.sea) {
            const mx = (A.x + B.x) / 2;
            const my = (A.y + B.y) / 2 - 14;
            const u = 1 - t;
            return [u * u * A.x + 2 * u * t * mx + t * t * B.x, u * u * A.y + 2 * u * t * my + t * t * B.y];
        }
        return [A.x + (B.x - A.x) * t, A.y + (B.y - A.y) * t];
    }

    /* ---------- Режим «Стройки» ---------- */

    // Весь мир тёмный, светятся только города и постройки игрока
    function drawBuildView(cw, ch) {
        ctx.save();
        ctx.fillStyle = "rgba(4,6,12,0.84)";
        ctx.fillRect(0, 0, cw, ch);
        ctx.restore();
        const S = G.geo.subs;
        const own = G.provinces.filter(function (p) { return p.owner === G.player; });
        const zoomed = view.s >= 2.2;
        const z = Math.min(2.8, Math.max(0.8, view.s / 2.8));
        const t = performance.now() / 1000;
        // Свои земли: слабое золотое свечение по области
        ctx.save();
        ctx.translate(view.tx, view.ty);
        ctx.scale(view.s, view.s);
        ctx.globalCompositeOperation = "lighter";
        own.forEach(function (p) {
            const r = 26 + p.dev * 4;
            const g = ctx.createRadialGradient(p.x, p.y, 0, p.x, p.y, r);
            g.addColorStop(0, "rgba(255,190,90,0.28)");
            g.addColorStop(1, "rgba(255,190,90,0)");
            ctx.fillStyle = g;
            ctx.beginPath();
            ctx.arc(p.x, p.y, r, 0, Math.PI * 2);
            ctx.fill();
        });
        ctx.restore();
        // Деревни и города своей страны светятся
        own.forEach(function (p) {
            p.subs.forEach(function (sid) {
                const sb = S[sid];
                const s0 = toScreen(sb.x, sb.y);
                if (s0[0] < -40 || s0[1] < -40 || s0[0] > cw + 40 || s0[1] > ch + 40) {
                    return;
                }
                ctx.save();
                ctx.shadowColor = "rgba(255,205,110,0.95)";
                ctx.shadowBlur = 14;
                if (zoomed) {
                    drawSettlement(sb, s0[0], s0[1], z, false);
                } else {
                    ctx.fillStyle = sb.kind === "city" ? "#ffd27a" : "rgba(255,214,140,0.8)";
                    const r0 = sb.kind === "city" ? 4 : 2;
                    ctx.beginPath();
                    ctx.arc(s0[0], s0[1], r0, 0, Math.PI * 2);
                    ctx.fill();
                }
                ctx.restore();
            });
            // Постройки области: значки у города
            const s0 = toScreen(p.x, p.y);
            if (s0[0] < -80 || s0[1] < -80 || s0[0] > cw + 80 || s0[1] > ch + 80) {
                return;
            }
            const marks = [["city", String(p.dev)]];
            if (p.fort) {
                marks.push(["fort", String(p.fort)]);
            }
            if (p.farm) {
                marks.push(["farm", String(p.farm)]);
            }
            if (p.mine) {
                marks.push(["mine", ""]);
            }
            if (p.tport) {
                marks.push(["anchor", ""]);
            }
            if (p.wport) {
                marks.push(["swords", ""]);
            }
            ctx.save();
            const fs = zoomed ? 13 : 11;
            ctx.font = "700 " + fs + "px system-ui, sans-serif";
            ctx.textAlign = "left";
            ctx.textBaseline = "middle";
            const icS = fs + 1;
            const parts = marks.map(function (m) { return icS + (m[1] ? 2 + ctx.measureText(m[1]).width : 0); });
            const inner = parts.reduce(function (a, b) { return a + b; }, 0) + (marks.length - 1) * 6;
            const w = inner + 14;
            const y = s0[1] + (zoomed ? 26 * z : 14);
            ctx.shadowColor = "rgba(255,200,100,0.7)";
            ctx.shadowBlur = 10;
            ctx.fillStyle = "rgba(30,22,10,0.85)";
            roundRect(s0[0] - w / 2, y - 10, w, 20, 8);
            ctx.fill();
            ctx.shadowBlur = 0;
            ctx.strokeStyle = "rgba(255,205,110,0.9)";
            ctx.lineWidth = 1;
            ctx.stroke();
            ctx.fillStyle = "#ffe9bd";
            let lx = s0[0] - inner / 2;
            marks.forEach(function (m, i) {
                drawIco(m[0], lx + icS / 2, y, icS, "#ffe9bd", 1.8);
                if (m[1]) {
                    ctx.fillText(m[1], lx + icS + 2, y + 0.5);
                }
                lx += parts[i] + 6;
            });
            ctx.textAlign = "center";
            // Идёт стройка: мигающее кольцо и полоска
            if (p.build) {
                const pulse = 0.5 + 0.5 * Math.sin(t * 3);
                ctx.strokeStyle = "rgba(120,220,255," + (0.5 + pulse * 0.5) + ")";
                ctx.lineWidth = 2;
                ctx.beginPath();
                ctx.arc(s0[0], s0[1], 12 + pulse * 4, 0, Math.PI * 2);
                ctx.stroke();
                const pct = 1 - p.build.left / p.build.total;
                ctx.fillStyle = "rgba(0,0,0,0.6)";
                ctx.fillRect(s0[0] - 18, y + 12, 36, 5);
                ctx.fillStyle = "#7fd8ff";
                ctx.fillRect(s0[0] - 18, y + 12, 36 * pct, 5);
                needDraw = true;
            }
            ctx.restore();
        });
    }

    /* ---------- Гладкие границы ---------- */

    // Собрать границы стран и берега в линии. Ступеньки пикселей сглаживаются:
    // берём середины шагов и дважды скругляем углы (алгоритм Чайкина)
    // Упростить ломаную (Дуглас — Пекер): ступеньки пикселей становятся прямыми
    function simplify(pts, eps) {
        const m = pts.length / 2;
        if (m < 3) {
            return pts;
        }
        const keep = new Uint8Array(m);
        keep[0] = 1;
        keep[m - 1] = 1;
        const stack = [0, m - 1];
        while (stack.length) {
            const b = stack.pop();
            const a = stack.pop();
            const ax = pts[a * 2];
            const ay = pts[a * 2 + 1];
            const dx = pts[b * 2] - ax;
            const dy = pts[b * 2 + 1] - ay;
            const len = Math.hypot(dx, dy) || 1;
            let best = -1;
            let bd = eps;
            for (let i = a + 1; i < b; i++) {
                const d = Math.abs((pts[i * 2] - ax) * dy - (pts[i * 2 + 1] - ay) * dx) / len;
                if (d > bd) {
                    bd = d;
                    best = i;
                }
            }
            if (best >= 0) {
                keep[best] = 1;
                stack.push(a, best, best, b);
            }
        }
        const out = [];
        for (let i = 0; i < m; i++) {
            if (keep[i]) {
                out.push(pts[i * 2], pts[i * 2 + 1]);
            }
        }
        return out;
    }

    // Отрезки сетки (пары номеров точек) в гладкие линии
    function segsToPath(segs, W1) {
        const n = segs.length / 2;
        const byPt = new Map();
        for (let s0 = 0; s0 < n; s0++) {
            for (let e = 0; e < 2; e++) {
                const pt = segs[s0 * 2 + e];
                const l = byPt.get(pt);
                if (l) {
                    l.push(s0);
                } else {
                    byPt.set(pt, [s0]);
                }
            }
        }
        const used = new Uint8Array(n);
        const path = new Path2D();
        for (let s0 = 0; s0 < n; s0++) {
            if (used[s0]) {
                continue;
            }
            used[s0] = 1;
            const chain = [segs[s0 * 2], segs[s0 * 2 + 1]];
            for (let dir = 0; dir < 2; dir++) {
                for (;;) {
                    const end = dir === 0 ? chain[chain.length - 1] : chain[0];
                    const list = byPt.get(end);
                    let next = -1;
                    for (let j = 0; j < list.length; j++) {
                        if (!used[list[j]]) {
                            next = list[j];
                            break;
                        }
                    }
                    if (next < 0) {
                        break;
                    }
                    used[next] = 1;
                    const other = segs[next * 2] === end ? segs[next * 2 + 1] : segs[next * 2];
                    if (dir === 0) {
                        chain.push(other);
                    } else {
                        chain.unshift(other);
                    }
                }
            }
            const closed = chain.length > 3 && chain[0] === chain[chain.length - 1];
            let pts = [];
            for (let j = 0; j < chain.length; j++) {
                const x = chain[j] % W1;
                pts.push(x, (chain[j] - x) / W1);
            }
            pts = simplify(pts, 0.9);
            for (let it = 0; it < 2 && pts.length >= 6; it++) {
                const q = [];
                const m = pts.length / 2;
                if (!closed) {
                    q.push(pts[0], pts[1]);
                }
                const lim = closed ? m - 1 : m - 1;
                for (let j = 0; j < lim; j++) {
                    const x0 = pts[j * 2];
                    const y0 = pts[j * 2 + 1];
                    const x1 = pts[j * 2 + 2];
                    const y1 = pts[j * 2 + 3];
                    q.push(x0 * 0.75 + x1 * 0.25, y0 * 0.75 + y1 * 0.25, x0 * 0.25 + x1 * 0.75, y0 * 0.25 + y1 * 0.75);
                }
                if (!closed) {
                    q.push(pts[pts.length - 2], pts[pts.length - 1]);
                } else {
                    q.push(q[0], q[1]);
                }
                pts = q;
            }
            path.moveTo(pts[0], pts[1]);
            for (let j = 2; j < pts.length; j += 2) {
                path.lineTo(pts[j], pts[j + 1]);
            }
        }
        return path;
    }

    // Собрать границы стран, областей и берега в гладкие линии
    function buildBorders() {
        const geo = G.geo;
        const W = geo.W;
        const H = geo.H;
        const W1 = W + 1;
        const provOf = geo.provOf;
        const P = G.provinces;
        const own = new Int16Array(W * H);
        for (let i = 0; i < W * H; i++) {
            const pr = provOf[i];
            own[i] = pr < 0 ? -3 : P[pr].owner;
        }
        const groups = new Map();
        const provSegs = [];
        const add = function (i, j, p1, p2) {
            const ka = own[i];
            const kb = own[j];
            if (ka === kb) {
                if (ka !== -3 && provOf[i] !== provOf[j]) {
                    provSegs.push(p1, p2);
                }
                return;
            }
            const lo = Math.min(ka, kb);
            const hi = Math.max(ka, kb);
            const key = lo * 1000 + hi;
            let g = groups.get(key);
            if (!g) {
                g = { a: lo, b: hi, segs: [] };
                groups.set(key, g);
            }
            g.segs.push(p1, p2);
        };
        for (let y = 0; y < H; y++) {
            for (let x = 0; x < W; x++) {
                const i = y * W + x;
                if (x < W - 1) {
                    add(i, i + 1, y * W1 + x + 1, (y + 1) * W1 + x + 1);
                }
                if (y < H - 1) {
                    add(i, i + W, (y + 1) * W1 + x, (y + 1) * W1 + x + 1);
                }
            }
        }
        const lines = [];
        groups.forEach(function (g) {
            lines.push({ a: g.a, b: g.b, coast: g.a === -3, path: segsToPath(g.segs, W1) });
        });
        lines.provPath = segsToPath(provSegs, W1);
        borderLines = lines;
        bordersDirty = false;
        bordersAt = performance.now();
    }

    // Рисуется внутри уже приближенного холста: толщина делится на масштаб
    function drawBorders() {
        if (!G || !G.geo) {
            return;
        }
        if (bordersDirty && (borderLines.length === 0 || performance.now() - bordersAt > 400)) {
            buildBorders();
        } else if (bordersDirty) {
            needDraw = true;
        }
        const k = 1 / view.s;
        const me = G.player;
        const t = performance.now();
        ctx.save();
        ctx.lineJoin = "round";
        ctx.lineCap = "round";
        // Границы областей внутри страны: тонкие
        // Границы всех провинций видны всегда: светлая кайма и тонкая тёмная линия
        if (borderLines.provPath) {
            const far = view.s < 0.9;
            ctx.strokeStyle = "rgba(255,246,222,0.35)";
            ctx.lineWidth = (far ? 1.8 : 2.4) * k;
            ctx.stroke(borderLines.provPath);
            ctx.strokeStyle = far ? "rgba(45,34,22,0.55)" : "rgba(45,34,22,0.7)";
            ctx.lineWidth = (far ? 0.7 : 1) * k;
            ctx.stroke(borderLines.provPath);
        }
        // Берега
        ctx.strokeStyle = "rgba(60,45,28,0.75)";
        ctx.lineWidth = Math.max(1.3 * k, 0.9);
        borderLines.forEach(function (l) {
            if (l.coast) {
                ctx.stroke(l.path);
            }
        });
        // Границы стран: светлая кайма и тёмная линия
        const front = [];
        borderLines.forEach(function (l) {
            if (l.coast || l.a < 0) {
                if (!l.coast && l.a === -1) {
                    ctx.strokeStyle = "rgba(255,246,222,0.4)";
                    ctx.lineWidth = 2.6 * k;
                    ctx.stroke(l.path);
                    ctx.strokeStyle = "rgba(45,34,22,0.8)";
                    ctx.lineWidth = 1.2 * k;
                    ctx.stroke(l.path);
                }
                return;
            }
            if (me >= 0 && C.atWar(G, l.a, l.b) && (l.a === me || l.b === me || (nationKnown(l.a) && nationKnown(l.b)))) {
                front.push(l);
            }
            ctx.strokeStyle = "rgba(255,248,228,0.55)";
            ctx.lineWidth = Math.max(4 * k, 1.6);
            ctx.stroke(l.path);
            ctx.strokeStyle = "rgba(40,30,26,0.9)";
            ctx.lineWidth = Math.max(1.9 * k, 0.6);
            ctx.stroke(l.path);
        });
        // Линия фронта: где идёт война. Своя война — красная, бегущий пунктир; чужая — оранжевая
        front.forEach(function (l) {
            const mine = l.a === me || l.b === me;
            ctx.save();
            ctx.shadowColor = mine ? "rgba(255,60,40,0.9)" : "rgba(255,150,40,0.7)";
            ctx.shadowBlur = 8;
            ctx.strokeStyle = mine ? "rgba(220,40,30,0.95)" : "rgba(235,140,40,0.85)";
            ctx.lineWidth = Math.max((mine ? 3.6 : 2.4) * k, mine ? 0.9 : 0.6);
            ctx.setLineDash([9 * k, 6 * k]);
            ctx.lineDashOffset = mine && !paused ? -(t / 50) * k : 0;
            ctx.stroke(l.path);
            ctx.restore();
        });
        if (front.some(function (l) { return l.a === me || l.b === me; }) && !paused) {
            needDraw = true;
        }
        ctx.restore();
    }

    function drawRouteLine(points, color, width, dash) {
        if (points.length < 2) {
            return;
        }
        ctx.save();
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        ctx.setLineDash(dash || []);
        ctx.beginPath();
        points.forEach(function (pt, i) {
            const s = toScreen(pt[0], pt[1]);
            if (i === 0) {
                ctx.moveTo(s[0], s[1]);
            } else {
                ctx.lineTo(s[0], s[1]);
            }
        });
        ctx.strokeStyle = "rgba(20,16,10,0.55)";
        ctx.lineWidth = width + 2.5;
        ctx.stroke();
        ctx.strokeStyle = color;
        ctx.lineWidth = width;
        ctx.stroke();
        ctx.restore();
    }

    function routePoints(startXY, path) {
        const pts = [startXY];
        path.forEach(function (q) {
            pts.push([G.geo.subs[q].x, G.geo.subs[q].y]);
        });
        return pts;
    }

    function drawDestMarker(sid, text, color) {
        const p = G.geo.subs[sid];
        const s = toScreen(p.x, p.y);
        ctx.save();
        ctx.beginPath();
        ctx.arc(s[0], s[1], 9, 0, Math.PI * 2);
        ctx.strokeStyle = color;
        ctx.lineWidth = 3;
        ctx.stroke();
        if (text) {
            ctx.font = "700 12px Inter, Arial, sans-serif";
            const w = ctx.measureText(text).width + 12;
            ctx.fillStyle = "rgba(20,18,14,0.85)";
            roundRect(s[0] - w / 2, s[1] - 34, w, 20, 6);
            ctx.fill();
            ctx.fillStyle = "#fff";
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText(text, s[0], s[1] - 24);
        }
        ctx.restore();
    }

    function shade(hex, k) {
        const c = hexRgb(hex);
        return "rgb(" + Math.round(Math.min(255, c[0] * k)) + "," + Math.round(Math.min(255, c[1] * k)) + "," + Math.round(Math.min(255, c[2] * k)) + ")";
    }

    // Домик как фигурка на столе: тень, стена, боковая стена, двускатная крыша
    function house3d(x, y, w, h, roof, z, tall) {
        const dd = w * 0.45;
        const hh = h * (tall || 1);
        ctx.fillStyle = "rgba(20,16,10,0.28)";
        ctx.beginPath();
        ctx.ellipse(x + dd * 0.6, y + 0.8 * z, w * 0.8, w * 0.28, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.lineWidth = Math.max(0.5, 0.35 * z);
        ctx.strokeStyle = "rgba(40,30,18,0.7)";
        // боковая стена
        ctx.fillStyle = "#cbbd9b";
        ctx.beginPath();
        ctx.moveTo(x + w / 2, y);
        ctx.lineTo(x + w / 2 + dd, y - dd * 0.55);
        ctx.lineTo(x + w / 2 + dd, y - hh - dd * 0.55);
        ctx.lineTo(x + w / 2, y - hh);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
        // передняя стена
        ctx.fillStyle = "#f2e9d3";
        ctx.fillRect(x - w / 2, y - hh, w, hh);
        ctx.strokeRect(x - w / 2, y - hh, w, hh);
        // дверь
        ctx.fillStyle = "#6b4f33";
        ctx.fillRect(x - w * 0.1, y - hh * 0.5, w * 0.2, hh * 0.5);
        // крыша: скат сбоку и фронтон
        const rh = w * 0.55;
        ctx.fillStyle = shade(roof, 0.72);
        ctx.beginPath();
        ctx.moveTo(x, y - hh - rh);
        ctx.lineTo(x + dd, y - hh - rh - dd * 0.55);
        ctx.lineTo(x + w / 2 + dd + 0.6 * z, y - hh - dd * 0.55);
        ctx.lineTo(x + w / 2 + 0.6 * z, y - hh);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
        ctx.fillStyle = roof;
        ctx.beginPath();
        ctx.moveTo(x - w / 2 - 0.6 * z, y - hh);
        ctx.lineTo(x, y - hh - rh);
        ctx.lineTo(x + w / 2 + 0.6 * z, y - hh);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
    }

    function tower3d(x, y, w, h, roof, z) {
        ctx.fillStyle = "rgba(20,16,10,0.28)";
        ctx.beginPath();
        ctx.ellipse(x + w * 0.4, y + 0.8 * z, w * 0.9, w * 0.3, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.lineWidth = Math.max(0.5, 0.35 * z);
        ctx.strokeStyle = "rgba(40,30,18,0.75)";
        ctx.fillStyle = "#bdb3a0";
        ctx.fillRect(x - w / 2, y - h, w, h);
        ctx.strokeRect(x - w / 2, y - h, w, h);
        ctx.fillStyle = "#9c917d";
        ctx.fillRect(x + w * 0.15, y - h, w * 0.35, h);
        // зубцы
        ctx.fillStyle = "#bdb3a0";
        for (let k = 0; k < 3; k++) {
            ctx.fillRect(x - w / 2 + k * w * 0.4, y - h - 1.6 * z, w * 0.22, 1.6 * z);
        }
        ctx.fillStyle = roof;
        ctx.beginPath();
        ctx.moveTo(x - w * 0.6, y - h - 1.6 * z);
        ctx.lineTo(x, y - h - w * 1.3);
        ctx.lineTo(x + w * 0.6, y - h - 1.6 * z);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
    }

    function wall3d(sx, sy, rx, ry, level, z) {
        const h = (1.6 + level * 0.9) * z;
        ctx.lineWidth = Math.max(1, (1 + level * 0.5) * z);
        ctx.strokeStyle = "#7f7564";
        ctx.beginPath();
        ctx.ellipse(sx, sy, rx, ry, 0, 0, Math.PI * 2);
        ctx.stroke();
        ctx.strokeStyle = "#c9bea8";
        ctx.beginPath();
        ctx.ellipse(sx, sy - h, rx, ry, 0, 0, Math.PI * 2);
        ctx.stroke();
        ctx.strokeStyle = "rgba(60,52,40,0.8)";
        ctx.lineWidth = Math.max(0.5, 0.4 * z);
        for (let k = 0; k < 10; k++) {
            const t = k / 10 * Math.PI * 2;
            const px = sx + Math.cos(t) * rx;
            const py = sy + Math.sin(t) * ry;
            if (Math.sin(t) > -0.2) {
                ctx.beginPath();
                ctx.moveTo(px, py);
                ctx.lineTo(px, py - h);
                ctx.stroke();
            }
        }
    }

    // Поля ферм: полосатые квадратики рядом с деревней
    function field3d(x, y, w, z, ripe) {
        ctx.save();
        ctx.translate(x, y);
        ctx.transform(1, 0, -0.5, 0.5, 0, 0);
        ctx.fillStyle = ripe ? "#d9b84a" : "#9fbf5a";
        ctx.fillRect(-w / 2, -w / 2, w, w);
        ctx.strokeStyle = ripe ? "#b8962e" : "#7c9a40";
        ctx.lineWidth = Math.max(0.6, 0.5 * z);
        for (let k = 1; k < 4; k++) {
            ctx.beginPath();
            ctx.moveTo(-w / 2, -w / 2 + k * w / 4);
            ctx.lineTo(w / 2, -w / 2 + k * w / 4);
            ctx.stroke();
        }
        ctx.strokeStyle = "rgba(60,50,30,0.6)";
        ctx.strokeRect(-w / 2, -w / 2, w, w);
        ctx.restore();
    }

    // Город, посёлок или деревня вблизи, как фигурки на столе
    // Вольные племена: юрты в степи и на равнине, типи в лесах, холмах и горах
    function yurt(x, y, w, z) {
        const h = w * 0.42;
        ctx.fillStyle = "rgba(40,30,15,0.25)";
        ctx.beginPath();
        ctx.ellipse(x, y + 1 * z, w * 0.62, w * 0.18, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.lineWidth = Math.max(0.6, 0.35 * z);
        ctx.strokeStyle = "rgba(50,35,20,0.9)";
        // Стенка из войлока с решёткой
        ctx.fillStyle = "#ece0c2";
        ctx.beginPath();
        ctx.rect(x - w / 2, y - h, w, h);
        ctx.fill();
        ctx.stroke();
        ctx.strokeStyle = "rgba(120,80,40,0.55)";
        ctx.beginPath();
        for (let k = 1; k < 5; k++) {
            const xx = x - w / 2 + w * k / 5;
            ctx.moveTo(xx - h * 0.4, y);
            ctx.lineTo(xx + h * 0.4, y - h);
        }
        ctx.stroke();
        // Купол
        ctx.strokeStyle = "rgba(50,35,20,0.9)";
        ctx.fillStyle = "#d6c39a";
        ctx.beginPath();
        ctx.moveTo(x - w / 2, y - h);
        ctx.quadraticCurveTo(x, y - h - w * 0.62, x + w / 2, y - h);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
        // Красная полоса и дверь
        ctx.strokeStyle = "#9a3b22";
        ctx.lineWidth = Math.max(0.8, 0.6 * z);
        ctx.beginPath();
        ctx.moveTo(x - w / 2, y - h);
        ctx.lineTo(x + w / 2, y - h);
        ctx.stroke();
        ctx.fillStyle = "#7a2e1a";
        ctx.fillRect(x - w * 0.1, y - h * 0.75, w * 0.2, h * 0.75);
        ctx.fillStyle = "#5a3a1e";
        ctx.beginPath();
        ctx.arc(x, y - h - w * 0.28, w * 0.07, 0, Math.PI * 2);
        ctx.fill();
    }

    function tipi(x, y, w, z) {
        const h = w * 1.25;
        ctx.fillStyle = "rgba(40,30,15,0.25)";
        ctx.beginPath();
        ctx.ellipse(x, y + 1 * z, w * 0.6, w * 0.16, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.lineWidth = Math.max(0.6, 0.35 * z);
        ctx.strokeStyle = "rgba(50,35,20,0.95)";
        // Шесты над вершиной
        ctx.beginPath();
        ctx.moveTo(x - w * 0.18, y - h - w * 0.28);
        ctx.lineTo(x + w * 0.08, y - h * 0.78);
        ctx.moveTo(x + w * 0.18, y - h - w * 0.28);
        ctx.lineTo(x - w * 0.08, y - h * 0.78);
        ctx.stroke();
        // Покрышка из шкур
        ctx.fillStyle = "#e2cda2";
        ctx.beginPath();
        ctx.moveTo(x, y - h);
        ctx.lineTo(x + w / 2, y);
        ctx.lineTo(x - w / 2, y);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
        // Узорные полосы
        ctx.save();
        ctx.clip();
        ctx.fillStyle = "#9a3b22";
        ctx.fillRect(x - w / 2, y - h * 0.62, w, h * 0.08);
        ctx.fillStyle = "#2f4f6a";
        ctx.fillRect(x - w / 2, y - h * 0.5, w, h * 0.05);
        ctx.restore();
        // Вход
        ctx.fillStyle = "#5a3a1e";
        ctx.beginPath();
        ctx.moveTo(x, y - h * 0.38);
        ctx.lineTo(x + w * 0.14, y);
        ctx.lineTo(x - w * 0.14, y);
        ctx.closePath();
        ctx.fill();
    }

    function tribalCamp(sb, p, sx, sy, z) {
        const steppe = p.terrain === "plains";
        const tent = steppe ? yurt : tipi;
        if (sb.kind === "city") {
            const ring = [[-9, 3], [9, 3], [-5, -5], [6, -5], [0, 8]];
            const n = Math.min(ring.length, 3 + Math.floor(p.dev / 2));
            for (let i = 0; i < n; i++) {
                tent(sx + ring[i][0] * z, sy + ring[i][1] * z, 6 * z, z);
            }
            tent(sx, sy + 1 * z, 9 * z, z);
            // Шест вождя с флажком племени
            ctx.strokeStyle = "rgba(40,28,14,0.95)";
            ctx.lineWidth = Math.max(0.8, 0.5 * z);
            ctx.beginPath();
            ctx.moveTo(sx + 12 * z, sy + 2 * z);
            ctx.lineTo(sx + 12 * z, sy - 14 * z);
            ctx.stroke();
            drawFlag(-1, sx + 12 * z, sy - 14 * z, 8 * z, 5.4 * z);
        } else if (sb.kind === "town") {
            tent(sx - 5 * z, sy, 6 * z, z);
            tent(sx + 5 * z, sy + 1 * z, 6 * z, z);
            tent(sx, sy - 5 * z, 5 * z, z);
        } else {
            tent(sx, sy, 5.5 * z, z);
            // Костёр
            ctx.fillStyle = "#e0782a";
            ctx.beginPath();
            ctx.arc(sx + 6 * z, sy + 2 * z, 1.1 * z, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    function drawSettlement(sb, sx, sy, z, fogged) {
        const p = G.provinces[sb.region];
        const owner = fogged ? G.known[p.id] : p.owner;
        if (owner === -1) {
            tribalCamp(sb, p, sx, sy, z);
            return;
        }
        const roof = owner >= 0 ? nation(owner).color : "#9a6b4a";
        const ripe = G.month >= 6 && G.month <= 8;
        if (sb.kind === "city") {
            const n = Math.max(2, p.dev + 1);
            const spots = [[-8, 3], [8, 3], [-4, -4], [5, -4], [0, 7], [-11, -2], [11, -2]];
            if (p.fort > 0) {
                wall3d(sx, sy + 1 * z, (15 + p.fort * 1.5) * z, (9 + p.fort) * z, p.fort, z);
            }
            for (let i = 0; i < n && i < spots.length; i++) {
                house3d(sx + spots[i][0] * z, sy + spots[i][1] * z, 5 * z, 4 * z, roof, z);
            }
            tower3d(sx, sy + 1 * z, 5 * z, 10 * z, roof, z);
            if (owner >= 0 && nation(owner).capital === p.id) {
                ctx.strokeStyle = "rgba(30,24,16,0.9)";
                ctx.lineWidth = Math.max(0.8, 0.5 * z);
                ctx.beginPath();
                ctx.moveTo(sx, sy - 14 * z);
                ctx.lineTo(sx, sy - 25 * z);
                ctx.stroke();
                drawFlag(owner, sx, sy - 25 * z, 10.5 * z, 7 * z);
            }
        } else if (sb.kind === "town") {
            house3d(sx - 4 * z, sy, 4.5 * z, 3.6 * z, roof, z);
            house3d(sx + 4 * z, sy + 1 * z, 4.5 * z, 3.6 * z, roof, z);
            house3d(sx, sy - 4 * z, 4 * z, 3.2 * z, roof, z, 1.4);
        } else {
            if (p.farm > 0 && !fogged) {
                for (let k = 0; k < p.farm; k++) {
                    field3d(sx - 8 * z + k * 7 * z, sy + 6 * z, 6 * z, z, ripe);
                }
            }
            house3d(sx, sy, 4 * z, 3 * z, shade(roof, 0.9), z);
        }
        // Занятая деревня: флажок захватчика
        if (sb.occ >= 0 && !fogged) {
            const oc = nation(sb.occ).color;
            ctx.strokeStyle = "rgba(30,24,16,0.9)";
            ctx.lineWidth = Math.max(0.8, 0.5 * z);
            ctx.beginPath();
            ctx.moveTo(sx + 7 * z, sy + 2 * z);
            ctx.lineTo(sx + 7 * z, sy - 9 * z);
            ctx.stroke();
            ctx.fillStyle = oc;
            ctx.fillRect(sx + 7 * z, sy - 9 * z, 6 * z, 4 * z);
            ctx.strokeRect(sx + 7 * z, sy - 9 * z, 6 * z, 4 * z);
        }
        if (p.build && sb.kind === "city" && !fogged) {
            const bx = sx - 11 * z;
            const by = sy + 11 * z;
            const bw = 22 * z;
            const bh = Math.max(2.5, 2.2 * z);
            ctx.strokeStyle = "#a67c2c";
            ctx.lineWidth = Math.max(0.8, 0.6 * z);
            const kx = sx + 15 * z;
            const ky = sy - 3 * z;
            ctx.beginPath();
            ctx.moveTo(kx, ky + 6 * z);
            ctx.lineTo(kx, ky - 8 * z);
            ctx.lineTo(kx + 7 * z, ky - 8 * z);
            ctx.moveTo(kx + 6 * z, ky - 8 * z);
            ctx.lineTo(kx + 6 * z, ky - 4 * z);
            ctx.moveTo(kx - 2 * z, ky + 6 * z);
            ctx.lineTo(kx + 2 * z, ky + 6 * z);
            ctx.stroke();
            ctx.fillStyle = "rgba(20,18,14,0.6)";
            ctx.fillRect(bx, by, bw, bh);
            ctx.fillStyle = "#f0b93a";
            ctx.fillRect(bx, by, bw * (1 - p.build.left / p.build.total), bh);
        }
    }

    // Фигурка войска: подставка цвета страны и воин по главному роду войск
    function drawFigure(sx, sy, mix, color, units, k, selectedNow, alpha, gen) {
        const t = C.mainTroop(mix);
        ctx.save();
        ctx.globalAlpha = alpha;
        const s = k;
        // тень и подставка
        ctx.fillStyle = "rgba(15,12,8,0.35)";
        ctx.beginPath();
        ctx.ellipse(sx + 2 * s, sy + 2 * s, 10 * s, 4 * s, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = shade(color, 0.6);
        ctx.beginPath();
        ctx.ellipse(sx, sy + 1.6 * s, 9 * s, 3.6 * s, 0, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = color;
        ctx.beginPath();
        ctx.ellipse(sx, sy, 9 * s, 3.6 * s, 0, 0, Math.PI * 2);
        ctx.fill();
        if (selectedNow) {
            ctx.strokeStyle = "#fff3c4";
            ctx.lineWidth = 2;
            ctx.stroke();
        }
        // Фигурка как шахматная: пешка для пехоты (с оружием рода войск), конь для конницы
        ctx.lineWidth = Math.max(0.8, 0.9 * s);
        ctx.strokeStyle = "rgba(25,20,14,0.9)";
        const metal = "#d3d8df";
        const grad = ctx.createLinearGradient(sx - 6 * s, 0, sx + 6 * s, 0);
        grad.addColorStop(0, shade(color, 1.45));
        grad.addColorStop(0.45, shade(color, 1.05));
        grad.addColorStop(1, shade(color, 0.62));
        // Оружие за фигуркой (копьё длинное, поэтому сзади)
        if (t === "spear") {
            ctx.save();
            ctx.lineWidth = Math.max(1, 1.1 * s);
            ctx.strokeStyle = "#5a3d22";
            ctx.beginPath();
            ctx.moveTo(sx + 5.5 * s, sy - 1 * s);
            ctx.lineTo(sx + 5.5 * s, sy - 24 * s);
            ctx.stroke();
            ctx.fillStyle = metal;
            ctx.strokeStyle = "rgba(25,20,14,0.9)";
            ctx.lineWidth = Math.max(0.6, 0.6 * s);
            ctx.beginPath();
            ctx.moveTo(sx + 4.2 * s, sy - 23 * s);
            ctx.lineTo(sx + 5.5 * s, sy - 28 * s);
            ctx.lineTo(sx + 6.8 * s, sy - 23 * s);
            ctx.closePath();
            ctx.fill();
            ctx.stroke();
            ctx.restore();
        }
        // Основание фигуры
        ctx.fillStyle = grad;
        ctx.beginPath();
        ctx.moveTo(sx - 7 * s, sy - 0.5 * s);
        ctx.lineTo(sx - 6 * s, sy - 3.2 * s);
        ctx.lineTo(sx + 6 * s, sy - 3.2 * s);
        ctx.lineTo(sx + 7 * s, sy - 0.5 * s);
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
        if (t === "horse") {
            // Шахматный конь: тело и голова коня в профиль
            ctx.beginPath();
            ctx.moveTo(sx - 5 * s, sy - 3.2 * s);
            ctx.lineTo(sx - 4.2 * s, sy - 10 * s);
            ctx.quadraticCurveTo(sx - 5 * s, sy - 17 * s, sx - 0.5 * s, sy - 21 * s);
            ctx.lineTo(sx + 1 * s, sy - 23 * s);
            ctx.lineTo(sx + 2.2 * s, sy - 20.5 * s);
            ctx.quadraticCurveTo(sx + 6.5 * s, sy - 18 * s, sx + 7 * s, sy - 13.5 * s);
            ctx.lineTo(sx + 5.2 * s, sy - 12 * s);
            ctx.lineTo(sx + 1.5 * s, sy - 14.2 * s);
            ctx.quadraticCurveTo(sx + 1.8 * s, sy - 9 * s, sx + 5 * s, sy - 3.2 * s);
            ctx.closePath();
            ctx.fill();
            ctx.stroke();
            // глаз и грива
            ctx.fillStyle = "rgba(25,20,14,0.9)";
            ctx.beginPath();
            ctx.arc(sx + 2.3 * s, sy - 17.6 * s, 0.75 * s, 0, Math.PI * 2);
            ctx.fill();
            ctx.strokeStyle = shade(color, 0.5);
            ctx.beginPath();
            ctx.moveTo(sx - 1.5 * s, sy - 19.5 * s);
            ctx.quadraticCurveTo(sx - 4.4 * s, sy - 14 * s, sx - 3.3 * s, sy - 8 * s);
            ctx.stroke();
        } else {
            // Пешка: тело, воротник и круглая голова
            ctx.beginPath();
            ctx.moveTo(sx - 5.2 * s, sy - 3.2 * s);
            ctx.quadraticCurveTo(sx - 2 * s, sy - 7 * s, sx - 2 * s, sy - 12 * s);
            ctx.lineTo(sx + 2 * s, sy - 12 * s);
            ctx.quadraticCurveTo(sx + 2 * s, sy - 7 * s, sx + 5.2 * s, sy - 3.2 * s);
            ctx.closePath();
            ctx.fill();
            ctx.stroke();
            ctx.beginPath();
            ctx.ellipse(sx, sy - 12.3 * s, 4.2 * s, 1.5 * s, 0, 0, Math.PI * 2);
            ctx.fill();
            ctx.stroke();
            const hg = ctx.createRadialGradient(sx - 1.3 * s, sy - 17.5 * s, 0.5 * s, sx, sy - 16.3 * s, 4 * s);
            hg.addColorStop(0, shade(color, 1.6));
            hg.addColorStop(1, shade(color, 0.8));
            ctx.fillStyle = hg;
            ctx.beginPath();
            ctx.arc(sx, sy - 16.4 * s, 3.7 * s, 0, Math.PI * 2);
            ctx.fill();
            ctx.stroke();
            // Знак рода войск на пешке
            ctx.lineWidth = Math.max(0.9, 1 * s);
            ctx.strokeStyle = "rgba(25,20,14,0.95)";
            if (t === "bow") {
                ctx.strokeStyle = "#5a3d22";
                ctx.beginPath();
                ctx.arc(sx - 4 * s, sy - 10 * s, 6 * s, -Math.PI / 2.4, Math.PI / 2.4);
                ctx.stroke();
                ctx.strokeStyle = "#efe6cf";
                ctx.lineWidth = Math.max(0.5, 0.5 * s);
                ctx.beginPath();
                ctx.moveTo(sx - 2.2 * s, sy - 15.6 * s);
                ctx.lineTo(sx - 2.2 * s, sy - 4.4 * s);
                ctx.stroke();
            } else if (t === "xbow") {
                ctx.strokeStyle = "#5a3d22";
                ctx.beginPath();
                ctx.moveTo(sx - 1 * s, sy - 8 * s);
                ctx.lineTo(sx + 8 * s, sy - 8 * s);
                ctx.stroke();
                ctx.strokeStyle = metal;
                ctx.beginPath();
                ctx.moveTo(sx + 6.5 * s, sy - 11.5 * s);
                ctx.quadraticCurveTo(sx + 8.5 * s, sy - 8 * s, sx + 6.5 * s, sy - 4.5 * s);
                ctx.stroke();
            } else if (t !== "spear") {
                // меч у пешки-мечника
                ctx.strokeStyle = metal;
                ctx.lineWidth = Math.max(1, 1.2 * s);
                ctx.beginPath();
                ctx.moveTo(sx + 3 * s, sy - 5 * s);
                ctx.lineTo(sx + 8.5 * s, sy - 15 * s);
                ctx.stroke();
                ctx.strokeStyle = "#7a5a2a";
                ctx.beginPath();
                ctx.moveTo(sx + 2.2 * s, sy - 7.6 * s);
                ctx.lineTo(sx + 5.4 * s, sy - 5.8 * s);
                ctx.stroke();
            }
        }
        if (selectedNow) {
            ctx.strokeStyle = "#fff3c4";
            ctx.lineWidth = 2;
            ctx.beginPath();
            ctx.ellipse(sx, sy, 11 * s, 4.6 * s, 0, 0, Math.PI * 2);
            ctx.stroke();
        }
        // Полководец: золотая звезда с уровнем
        if (gen !== undefined && gen !== null) {
            const gx = sx - 9 * s;
            const gy = sy - 20 * s;
            const R = 4.6 * Math.max(1, s * 0.85);
            ctx.fillStyle = "#f2c230";
            ctx.strokeStyle = "#5a3d06";
            ctx.lineWidth = 1;
            ctx.beginPath();
            for (let i = 0; i < 10; i++) {
                const r2 = i % 2 ? R * 0.45 : R;
                const an = -Math.PI / 2 + i * Math.PI / 5;
                const px = gx + Math.cos(an) * r2;
                const py2 = gy + Math.sin(an) * r2;
                if (i) {
                    ctx.lineTo(px, py2);
                } else {
                    ctx.moveTo(px, py2);
                }
            }
            ctx.closePath();
            ctx.fill();
            ctx.stroke();
            ctx.fillStyle = "#3a2604";
            ctx.font = "800 " + Math.round(R * 1.3) + "px Inter, Arial, sans-serif";
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText(String(gen), gx, gy + R * 1.9);
        }
        // табличка с числом воинов
        const label = menShort(units);
        ctx.font = "800 " + Math.round(10 * Math.max(1, s * 0.9)) + "px Inter, Arial, sans-serif";
        const w = ctx.measureText(label).width + 8;
        const py = sy + 4 * s;
        ctx.fillStyle = selectedNow ? "#fff3c4" : "rgba(255,255,255,0.95)";
        ctx.strokeStyle = shade(color, 0.6);
        ctx.lineWidth = 1.5;
        roundRect(sx - w / 2, py, w, 13 * Math.max(1, s * 0.9), 4);
        ctx.fill();
        ctx.stroke();
        ctx.fillStyle = "#1d1a14";
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillText(label, sx, py + 6.8 * Math.max(1, s * 0.9));
        ctx.restore();
        return { x: sx - 13 * s, y: sy - 26 * s, w: 26 * s, h: 26 * s + 18 * Math.max(1, s * 0.9) };
    }

    // Значок ресурса: кружок с картинкой. Добываемый — в золотой оправе
    function drawResource(p, x, y, z) {
        const R = C.RESOURCES[p.res];
        if (!R) {
            return;
        }
        const r = Math.max(7, 8 * z);
        ctx.save();
        ctx.fillStyle = R.kind === "strategic" ? "rgba(235,240,248,0.92)" : R.kind === "food" ? "rgba(225,245,255,0.92)" : "rgba(255,244,214,0.95)";
        ctx.strokeStyle = p.mine ? "#d9a520" : "rgba(40,30,20,0.6)";
        ctx.lineWidth = p.mine ? 2 : 1;
        ctx.beginPath();
        ctx.arc(x, y, r, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
        ctx.restore();
        drawIco(p.res, x, y, r * 1.35, R.kind === "luxury" ? "#7a4f0e" : R.kind === "food" ? "#1d5a7a" : "#2e2a26", 2.2);
    }

    function drawBadge(sx, sy, label, color, bold, alpha) {
        ctx.save();
        ctx.globalAlpha = alpha;
        ctx.font = "700 11px Inter, Arial, sans-serif";
        const w = ctx.measureText(label).width + 10;
        ctx.fillStyle = color;
        roundRect(sx - w / 2 - 1.5, sy - 9.5, w + 3, 19, 6);
        ctx.fill();
        ctx.fillStyle = bold ? "#ffffff" : "rgba(255,255,255,0.92)";
        roundRect(sx - w / 2, sy - 8, w, 16, 5);
        ctx.fill();
        ctx.fillStyle = "#1d1a14";
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillText(label, sx, sy + 0.5);
        ctx.restore();
        return w + 3;
    }

    /* ---------- Мини-карта в правом верхнем углу ---------- */
    const mini = { el: $("mini"), cv: $("miniCanvas"), base: null, stamp: "", colors: {}, w: 0, h: 0 };

    function miniRGB(c) {
        if (mini.colors[c]) {
            return mini.colors[c];
        }
        const t = document.createElement("canvas").getContext("2d");
        t.fillStyle = "#000";
        t.fillStyle = c;
        t.fillRect(0, 0, 1, 1);
        const d = t.getImageData(0, 0, 1, 1).data;
        mini.colors[c] = [d[0], d[1], d[2]];
        return mini.colors[c];
    }

    function miniShown() {
        return Boolean(mini.el && G && (mode === "play" || mode === "pick") && !settings.miniHidden);
    }

    function buildMini() {
        const W = G.geo.W;
        const H = G.geo.H;
        const mr = els.mapWrap.getBoundingClientRect();
        const mw = Math.max(90, Math.round(Math.min(isPhone() ? 116 : 180, mr.width * 0.3, mr.height * 0.24 * W / H)));
        const mh = Math.round(mw * H / W);
        mini.w = mw;
        mini.h = mh;
        const dpr = Math.min(2, window.devicePixelRatio || 1);
        const pw = Math.round(mw * dpr);
        const ph = Math.round(mh * dpr);
        if (!mini.base || mini.base.width !== pw) {
            mini.base = document.createElement("canvas");
        }
        mini.base.width = pw;
        mini.base.height = ph;
        const bc = mini.base.getContext("2d");
        const img = bc.createImageData(pw, ph);
        const D = img.data;
        const P = G.provinces;
        const fog = mode === "play" && visible;
        const cache = {};
        for (let y = 0; y < ph; y++) {
            const gy = Math.min(H - 1, Math.floor(y * H / ph));
            for (let x = 0; x < pw; x++) {
                const gx = Math.min(W - 1, Math.floor(x * W / pw));
                const pid = G.geo.provOf[gy * W + gx];
                let r = 28;
                let g = 46;
                let b = 64;
                if (pid >= 0) {
                    let c = cache[pid];
                    if (!c) {
                        if (fog && !explored(pid)) {
                            c = [38, 36, 32];
                        } else {
                            const o = fog ? shownOwner(pid) : P[pid].owner;
                            c = o >= 0 && nation(o) ? miniRGB(nation(o).color).slice() : [150, 142, 118];
                            if (fog && !isVisible(pid)) {
                                c = [c[0] * 0.55 + 30, c[1] * 0.55 + 30, c[2] * 0.55 + 30];
                            }
                            if (o === G.player && mode === "play") {
                                c = [Math.min(255, c[0] + 25), Math.min(255, c[1] + 25), Math.min(255, c[2] + 25)];
                            }
                        }
                        cache[pid] = c;
                    }
                    r = c[0];
                    g = c[1];
                    b = c[2];
                }
                const i = (y * pw + x) * 4;
                D[i] = r;
                D[i + 1] = g;
                D[i + 2] = b;
                D[i + 3] = 255;
            }
        }
        bc.putImageData(img, 0, 0);
    }

    function drawMini() {
        if (!mini.el) {
            return;
        }
        const show = miniShown();
        mini.el.hidden = !(mini.el && G && (mode === "play" || mode === "pick"));
        mini.el.classList.toggle("folded", !show);
        if (!show) {
            return;
        }
        const mr = els.mapWrap.getBoundingClientRect();
        const stamp = [G.year, G.month, G.day, G.player, mode, Math.round(mr.width), Math.round(mr.height), window.devicePixelRatio].join(":");
        if (stamp !== mini.stamp || !mini.base) {
            mini.stamp = stamp;
            buildMini();
        }
        const dpr = Math.min(2, window.devicePixelRatio || 1);
        const cv = mini.cv;
        if (cv.width !== mini.base.width || cv.height !== mini.base.height) {
            cv.width = mini.base.width;
            cv.height = mini.base.height;
            cv.style.width = mini.w + "px";
            cv.style.height = mini.h + "px";
        }
        const m = cv.getContext("2d");
        m.setTransform(1, 0, 0, 1, 0, 0);
        m.drawImage(mini.base, 0, 0);
        m.setTransform(dpr, 0, 0, dpr, 0, 0);
        const k = mini.w / G.geo.W;
        // Свои войска — золотые точки
        if (mode === "play") {
            m.fillStyle = "#ffd84a";
            G.armies.forEach(function (a) {
                if (a.owner === G.player) {
                    const pos = armyPos(a);
                    m.fillRect(pos[0] * k - 1.5, pos[1] * k - 1.5, 3, 3);
                }
            });
        }
        // Что сейчас видно на экране
        const rect = els.mapWrap.getBoundingClientRect();
        const x0 = -view.tx / view.s * k;
        const y0 = -view.ty / view.s * k;
        const w = rect.width / view.s * k;
        const h = rect.height / view.s * k;
        m.save();
        m.beginPath();
        m.rect(0, 0, mini.w, mini.h);
        m.clip();
        m.strokeStyle = "rgba(0,0,0,0.6)";
        m.lineWidth = 3;
        m.strokeRect(x0, y0, w, h);
        m.strokeStyle = "#ffd84a";
        m.lineWidth = 1.2;
        m.strokeRect(x0, y0, w, h);
        m.restore();
    }

    function miniJump(e) {
        const r = mini.cv.getBoundingClientRect();
        const wx = (e.clientX - r.left) / r.width * G.geo.W;
        const wy = (e.clientY - r.top) / r.height * G.geo.H;
        const mr = els.mapWrap.getBoundingClientRect();
        view.tx = mr.width / 2 - wx * view.s;
        view.ty = mr.height / 2 - wy * view.s;
        clampView();
        draw();
    }

    if (mini.el) {
        let miniDown = false;
        mini.cv.addEventListener("pointerdown", function (e) {
            if (!G) {
                return;
            }
            e.stopPropagation();
            miniDown = true;
            try {
                mini.cv.setPointerCapture(e.pointerId);
            } catch (err) {}
            miniJump(e);
        });
        mini.cv.addEventListener("pointermove", function (e) {
            if (miniDown) {
                miniJump(e);
            }
        });
        mini.cv.addEventListener("pointerup", function () {
            miniDown = false;
        });
        mini.cv.addEventListener("pointercancel", function () {
            miniDown = false;
        });
        $("miniToggle").addEventListener("click", function () {
            settings.miniHidden = !settings.miniHidden;
            saveSettings();
            $("miniToggle").textContent = settings.miniHidden ? "▣" : "−";
            $("miniToggle").title = settings.miniHidden ? "Показать мини-карту" : "Свернуть мини-карту";
            draw();
        });
        $("miniToggle").textContent = settings.miniHidden ? "▣" : "−";
    }

    /* ---------- Бумажная карта: пергамент, сетка, рамка, роза ветров ---------- */
    let paperPat = null;

    function paperPattern() {
        if (paperPat) {
            return paperPat;
        }
        const S = 256;
        const c = document.createElement("canvas");
        c.width = S;
        c.height = S;
        const g = c.getContext("2d");
        g.fillStyle = "#efdfb6";
        g.fillRect(0, 0, S, S);
        // Пятна и разводы старой бумаги
        let seed = 7;
        const rnd = function () {
            seed = (seed * 16807) % 2147483647;
            return seed / 2147483647;
        };
        for (let i = 0; i < 70; i++) {
            const x = rnd() * S;
            const y = rnd() * S;
            const r = 8 + rnd() * 40;
            const gr = g.createRadialGradient(x, y, 0, x, y, r);
            const dark = rnd() < 0.6;
            gr.addColorStop(0, dark ? "rgba(150,110,60,0.10)" : "rgba(255,248,225,0.18)");
            gr.addColorStop(1, "rgba(0,0,0,0)");
            g.fillStyle = gr;
            for (let ox = -S; ox <= S; ox += S) {
                for (let oy = -S; oy <= S; oy += S) {
                    g.beginPath();
                    g.arc(x + ox, y + oy, r, 0, Math.PI * 2);
                    g.fill();
                }
            }
        }
        // Волокна
        const img = g.getImageData(0, 0, S, S);
        for (let i = 0; i < img.data.length; i += 4) {
            const n = (rnd() - 0.5) * 14;
            img.data[i] += n;
            img.data[i + 1] += n;
            img.data[i + 2] += n * 0.8;
        }
        g.putImageData(img, 0, 0);
        paperPat = ctx.createPattern(c, "repeat");
        return paperPat;
    }

    // Самый «морской» угол карты для розы ветров
    function roseSpot() {
        if (G.geo._rose) {
            return G.geo._rose;
        }
        const W = G.geo.W;
        const H = G.geo.H;
        const R = Math.round(Math.min(W, H) * 0.075);
        const m = R + 14;
        const spots = [[m, m], [W - m, m], [m, H - m], [W - m, H - m]];
        let best = spots[0];
        let bestLand = Infinity;
        spots.forEach(function (sp) {
            let landN = 0;
            for (let y = sp[1] - R; y <= sp[1] + R; y += 4) {
                for (let x = sp[0] - R; x <= sp[0] + R; x += 4) {
                    if (G.geo.provOf[y * W + x] >= 0) {
                        landN++;
                    }
                }
            }
            if (landN < bestLand) {
                bestLand = landN;
                best = sp;
            }
        });
        G.geo._rose = { x: best[0], y: best[1], r: R };
        return G.geo._rose;
    }

    function drawRose(x, y, r) {
        ctx.save();
        ctx.translate(x, y);
        const ink = "rgba(70,45,20,0.85)";
        ctx.lineWidth = r * 0.025;
        ctx.strokeStyle = ink;
        ctx.beginPath();
        ctx.arc(0, 0, r * 0.82, 0, Math.PI * 2);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(0, 0, r * 0.74, 0, Math.PI * 2);
        ctx.stroke();
        // Деления по кругу
        for (let i = 0; i < 32; i++) {
            const a = i / 32 * Math.PI * 2;
            ctx.beginPath();
            ctx.moveTo(Math.cos(a) * r * 0.74, Math.sin(a) * r * 0.74);
            ctx.lineTo(Math.cos(a) * r * (i % 4 ? 0.78 : 0.82), Math.sin(a) * r * (i % 4 ? 0.78 : 0.82));
            ctx.stroke();
        }
        // Лучи: длинные стороны света и короткие промежуточные
        [[0, 1], [Math.PI / 4, 0.55]].forEach(function (set) {
            for (let k = 0; k < 4; k++) {
                const a = set[0] + k * Math.PI / 2 - Math.PI / 2;
                const len = r * set[1];
                const w = r * (set[1] === 1 ? 0.14 : 0.1);
                const tx = Math.cos(a) * len;
                const ty = Math.sin(a) * len;
                const px = Math.cos(a + Math.PI / 2) * w;
                const py = Math.sin(a + Math.PI / 2) * w;
                ctx.beginPath();
                ctx.moveTo(0, 0);
                ctx.lineTo(tx, ty);
                ctx.lineTo(px, py);
                ctx.closePath();
                ctx.fillStyle = "rgba(70,45,20,0.9)";
                ctx.fill();
                ctx.beginPath();
                ctx.moveTo(0, 0);
                ctx.lineTo(tx, ty);
                ctx.lineTo(-px, -py);
                ctx.closePath();
                ctx.fillStyle = "rgba(245,230,195,0.95)";
                ctx.fill();
                ctx.stroke();
            }
        });
        ctx.beginPath();
        ctx.arc(0, 0, r * 0.06, 0, Math.PI * 2);
        ctx.fillStyle = "#b8862b";
        ctx.fill();
        ctx.stroke();
        ctx.fillStyle = ink;
        ctx.font = "700 " + Math.round(r * 0.2) + "px Georgia, serif";
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillText("С", 0, -r * 1.0);
        ctx.font = "600 " + Math.round(r * 0.14) + "px Georgia, serif";
        ctx.fillText("Ю", 0, r * 0.97);
        ctx.fillText("З", -r * 0.97, 0);
        ctx.fillText("В", r * 0.97, 0);
        ctx.restore();
    }

    function drawPaper() {
        const W = G.geo.W;
        const H = G.geo.H;
        const px = 1 / view.s;
        // Пергамент поверх красок: всё становится как нарисованным на старой бумаге
        ctx.save();
        ctx.globalCompositeOperation = "multiply";
        ctx.fillStyle = paperPattern();
        ctx.fillRect(0, 0, W, H);
        ctx.restore();
        // Затемнение к краям листа
        ctx.save();
        const vg = ctx.createRadialGradient(W / 2, H / 2, Math.min(W, H) * 0.35, W / 2, H / 2, Math.hypot(W, H) * 0.56);
        vg.addColorStop(0, "rgba(90,60,25,0)");
        vg.addColorStop(1, "rgba(90,60,25,0.35)");
        ctx.fillStyle = vg;
        ctx.fillRect(0, 0, W, H);
        ctx.restore();
        // Сетка широт и долгот
        ctx.save();
        ctx.strokeStyle = "rgba(80,50,20,0.28)";
        ctx.lineWidth = Math.max(0.5, px * 0.9);
        ctx.setLineDash([6 * px, 5 * px]);
        const cols = 12;
        const rows = Math.round(cols * H / W);
        ctx.beginPath();
        for (let i = 1; i < cols; i++) {
            ctx.moveTo(W * i / cols, 0);
            ctx.lineTo(W * i / cols, H);
        }
        for (let j = 1; j < rows; j++) {
            ctx.moveTo(0, H * j / rows);
            ctx.lineTo(W, H * j / rows);
        }
        ctx.stroke();
        // Экватор чуть ярче
        ctx.setLineDash([]);
        ctx.strokeStyle = "rgba(140,40,20,0.35)";
        ctx.beginPath();
        ctx.moveTo(0, H / 2);
        ctx.lineTo(W, H / 2);
        ctx.stroke();
        ctx.restore();
        // Роза ветров в самом морском углу
        const rs = roseSpot();
        drawRose(rs.x, rs.y, rs.r);
        // Рамка листа: двойная линия и шкала из чёрно-белых делений
        ctx.save();
        const b = 10;
        ctx.fillStyle = "#e9d6a7";
        ctx.fillRect(-b - 4, -b - 4, W + 2 * b + 8, b + 4);
        ctx.fillRect(-b - 4, H, W + 2 * b + 8, b + 4);
        ctx.fillRect(-b - 4, -b - 4, b + 4, H + 2 * b + 8);
        ctx.fillRect(W, -b - 4, b + 4, H + 2 * b + 8);
        const seg = W / 48;
        ctx.fillStyle = "#3b2a17";
        for (let i = 0; i * seg < W; i += 2) {
            ctx.fillRect(i * seg, -b, seg, b * 0.45);
            ctx.fillRect(i * seg, H + b * 0.55, seg, b * 0.45);
        }
        for (let j = 0; j * seg < H; j += 2) {
            ctx.fillRect(-b, j * seg, b * 0.45, seg);
            ctx.fillRect(W + b * 0.55, j * seg, b * 0.45, seg);
        }
        ctx.strokeStyle = "#3b2a17";
        ctx.lineWidth = Math.max(0.8, 1.4 * px);
        ctx.strokeRect(0, 0, W, H);
        ctx.strokeRect(-b, -b, W + 2 * b, H + 2 * b);
        ctx.lineWidth = Math.max(1, 2.5 * px);
        ctx.strokeRect(-b - 4, -b - 4, W + 2 * b + 8, H + 2 * b + 8);
        ctx.restore();
    }

    function drawNow() {
        needDraw = false;
        if (!G || !mapCanvas) {
            return;
        }
        drawMini();
        const dpr = dprNow();
        const cw = els.canvas.width / dpr;
        const ch = els.canvas.height / dpr;
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        if (settings.paper) {
            // Стол под картой: тёмное дерево
            ctx.fillStyle = "#1d1711";
        } else {
            ctx.fillStyle = visible ? "#4b5666" : "#5086ac";
        }
        ctx.fillRect(0, 0, cw, ch);
        tokens = [];

        ctx.save();
        ctx.translate(view.tx, view.ty);
        ctx.scale(view.s, view.s);
        ctx.imageSmoothingEnabled = true;
        ctx.imageSmoothingQuality = "high";
        ctx.drawImage(mapCanvas, 0, 0);
        if (visible && fogCanvas) {
            ctx.drawImage(fogCanvas, 0, 0, fogCanvas.width * FOG_K, fogCanvas.height * FOG_K);
        }
        if (settings.paper) {
            drawPaper();
        }
        drawBorders();
        ctx.drawImage(hlCanvas, 0, 0);
        if (spot.alpha > 0.01 && spot.painted >= 0) {
            ctx.globalAlpha = spot.alpha;
            ctx.drawImage(spotCanvas, 0, 0);
            ctx.shadowColor = "rgba(255,214,120,0.95)";
            ctx.shadowBlur = 16;
            ctx.drawImage(edgeCanvas, 0, 0);
            ctx.shadowBlur = 0;
            ctx.globalAlpha = 1;
        }
        ctx.restore();

        if (buildView) {
            drawBuildView(cw, ch);
            return;
        }

        const spotOn = spot.alpha > 0.3 && spot.nation >= 0;
        const dim = function (owner) {
            return spotOn && owner !== spot.nation ? 0.45 : 1;
        };
        const zoomed = view.s >= 2.2;
        const z = Math.min(2.8, Math.max(0.8, view.s / 2.8));

        // Города и ресурсы
        if (zoomed) {
            // Города, посёлки и деревни (сначала дальние, потом ближние)
            const vis = G.geo.subs.filter(function (sb) {
                const s = toScreen(sb.x, sb.y);
                return s[0] > -40 && s[1] > -40 && s[0] < cw + 40 && s[1] < ch + 40;
            }).sort(function (a, b) { return a.y - b.y; });
            vis.forEach(function (sb) {
                // Города видно и в тени, только приглушённо
                const s = toScreen(sb.x, sb.y);
                const seen = isVisible(sb.region);
                ctx.save();
                ctx.globalAlpha = dim(shownOwner(sb.region)) * (seen ? 1 : 0.6);
                drawSettlement(sb, s[0], s[1], z, !seen);
                ctx.restore();
            });
        } else if (view.s >= 1.1) {
            // Издали: точки городов
            G.provinces.forEach(function (p) {
                const s = toScreen(p.x, p.y);
                if (s[0] < -10 || s[1] < -10 || s[0] > cw + 10 || s[1] > ch + 10) {
                    return;
                }
                ctx.fillStyle = isVisible(p.id) ? "rgba(40,30,20,0.75)" : "rgba(225,215,190,0.7)";
                ctx.fillRect(s[0] - 2, s[1] - 2, 4, 4);
            });
        }
        G.provinces.forEach(function (p) {
            const s = toScreen(p.x, p.y);
            if (!p.res || !explored(p.id) || view.s < 1.25 || s[0] < -40 || s[1] < -40 || s[0] > cw + 40 || s[1] > ch + 40) {
                return;
            }
            ctx.save();
            ctx.globalAlpha = dim(shownOwner(p.id)) * (isVisible(p.id) ? 1 : 0.45);
            drawResource(p, s[0] + (zoomed ? 20 * z : 10), s[1] - (zoomed ? 14 * z : 8), zoomed ? z : 0.85);
            ctx.restore();
        });

        // Названия стран
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        nationLabels.forEach(function (l) {
            const n = nation(l.id);
            if (!n || !n.alive) {
                return;
            }
            const size = l.size * view.s;
            if (size < 9 || (zoomed && size > 60)) {
                return;
            }
            const s = toScreen(l.x, l.y);
            ctx.save();
            ctx.globalAlpha = dim(l.id) * (zoomed ? 0.55 : 1);
            ctx.font = "700 " + Math.min(size, 46) + "px Georgia, 'Times New Roman', serif";
            ctx.lineWidth = Math.max(2, size / 7);
            ctx.strokeStyle = "rgba(255,250,235,0.55)";
            ctx.fillStyle = "rgba(40,30,20,0.72)";
            const text = n.base.toUpperCase().split("").join(" ");
            ctx.strokeText(text, s[0], s[1]);
            ctx.fillText(text, s[0], s[1]);
            if (!zoomed) {
                const fh = Math.max(8, Math.min(22, Math.min(size, 46) * 0.62));
                const tw = ctx.measureText(text).width;
                drawFlag(l.id, s[0] - tw / 2 - fh * 1.5 - fh * 0.4, s[1] - fh / 2, fh * 1.5, fh);
            }
            ctx.restore();
        });

        // Торговые пути: у каждой страны свой цвет, свои — золотые. Перерезанные — красный пунктир
        if (G.trades && G.player >= 0) {
            const tnow2 = performance.now() / 1000;
            Object.keys(G.trades).forEach(function (k) {
                const pr = k.split("|").map(Number);
                const a = pr[0];
                const b = pr[1];
                if (!nation(a) || !nation(b) || !nation(a).alive || !nation(b).alive) {
                    return;
                }
                const mineRoute = a === G.player || b === G.player;
                const spied = C.spyLeft(G, a) > 0 || C.spyLeft(G, b) > 0;
                if (!mineRoute && !spied && !(nationKnown(a) && nationKnown(b))) {
                    return;
                }
                const path = C.tradeRoute(G, a, b);
                if (!path || path.length < 2) {
                    return;
                }
                const cut = C.routeCut(G, a, b);
                const pts = path.map(function (pid) { return toScreen(G.provinces[pid].x, G.provinces[pid].y); });
                ctx.save();
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                ctx.beginPath();
                pts.forEach(function (q, i) {
                    if (i) {
                        ctx.lineTo(q[0], q[1]);
                    } else {
                        ctx.moveTo(q[0], q[1]);
                    }
                });
                if (cut) {
                    ctx.strokeStyle = "rgba(230,60,50,0.85)";
                    ctx.lineWidth = 2;
                    ctx.setLineDash([4, 6]);
                    ctx.stroke();
                } else {
                    const col = mineRoute ? "#ffd24a" : nation(a).color;
                    ctx.shadowColor = col;
                    ctx.shadowBlur = mineRoute ? 10 : 6;
                    ctx.strokeStyle = col;
                    ctx.globalAlpha = mineRoute ? 0.9 : 0.55;
                    ctx.lineWidth = mineRoute ? 3 : 2;
                    ctx.stroke();
                    // Караван бежит по пути
                    let total = 0;
                    const seg = [];
                    for (let i = 1; i < pts.length; i++) {
                        const d = Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]);
                        seg.push(d);
                        total += d;
                    }
                    if (total > 0) {
                        const speed = paused ? 0 : 40;
                        let pos = ((tnow2 * speed + a * 31 + b * 17) % total + total) % total;
                        let i = 0;
                        while (i < seg.length - 1 && pos > seg[i]) {
                            pos -= seg[i];
                            i++;
                        }
                        const f = seg[i] ? pos / seg[i] : 0;
                        const cx = pts[i][0] + (pts[i + 1][0] - pts[i][0]) * f;
                        const cy = pts[i][1] + (pts[i + 1][1] - pts[i][1]) * f;
                        ctx.globalAlpha = 1;
                        ctx.shadowBlur = 8;
                        ctx.fillStyle = mineRoute ? "#fff2b0" : "#ffffff";
                        ctx.beginPath();
                        ctx.arc(cx, cy, mineRoute ? 3.5 : 2.5, 0, Math.PI * 2);
                        ctx.fill();
                        if (!paused) {
                            needDraw = true;
                        }
                    }
                }
                ctx.restore();
            });
        }

        // Столицы стран, где сидят наши шпионы, светятся
        if (G.player >= 0) {
            const pulse = (Math.sin(performance.now() / 400) + 1) / 2;
            G.nations.forEach(function (n) {
                if (!n.alive || n.id === G.player || C.spyLeft(G, n.id) <= 0 || n.capital < 0) {
                    return;
                }
                const cp = G.provinces[n.capital];
                const s0 = toScreen(cp.x, cp.y);
                ctx.save();
                const g = ctx.createRadialGradient(s0[0], s0[1], 2, s0[0], s0[1], 34 + pulse * 10);
                g.addColorStop(0, "rgba(255,214,74,0.75)");
                g.addColorStop(1, "rgba(255,214,74,0)");
                ctx.fillStyle = g;
                ctx.beginPath();
                ctx.arc(s0[0], s0[1], 34 + pulse * 10, 0, Math.PI * 2);
                ctx.fill();
                ctx.strokeStyle = "rgba(255,226,120," + (0.5 + pulse * 0.5) + ")";
                ctx.lineWidth = 2;
                ctx.beginPath();
                ctx.arc(s0[0], s0[1], 14 + pulse * 6, 0, Math.PI * 2);
                ctx.stroke();
                ctx.restore();
                if (!paused) {
                    needDraw = true;
                }
            });
        }

        // Пути своих войск
        if (G.player >= 0) {
            G.armies.forEach(function (a) {
                if (a.owner !== G.player) {
                    return;
                }
                const isSel = isSelArmy(a.id);
                drawRouteLine(routePoints(armyPos(a), a.path), isSel ? "#fff3c4" : "rgba(255,255,255,0.55)", isSel ? 3 : 1.6, isSel ? [8, 6] : [4, 5]);
                if (isSel && a.path.length) {
                    drawDestMarker(a.path[a.path.length - 1], moveText(C.daysLeft(G, a)), "#fff3c4");
                }
            });
        }

        // Путь под курсором
        const lead = leadSel();
        if (lead && hoverRoute && hoverPid >= 0) {
            const army = lead.kind === "army" ? armyById(lead.id) : null;
            const start = lead.kind === "garrison" ? [G.provinces[lead.pid].x, G.provinces[lead.pid].y] : (army ? armyPos(army) : null);
            if (start) {
                const path = army && army.path.length ? [army.path[0]].concat(hoverRoute.path) : hoverRoute.path;
                drawRouteLine(routePoints(start, path), hoverRoute.bad ? "rgba(255,120,120,0.9)" : "rgba(170,255,190,0.95)", 2.5, [6, 5]);
                drawDestMarker(hoverPid, hoverRoute.label, hoverRoute.bad ? "#ff8a8a" : "#aaffbe");
            }
        }

        // Войска в провинциях
        const showAll = view.s >= 0.95;
        G.provinces.forEach(function (p) {
            if (p.army <= 0 || !isVisible(p.id)) {
                return;
            }
            const mine = G.player >= 0 && p.owner === G.player;
            const enemy = G.player >= 0 && p.owner >= 0 && C.atWar(G, G.player, p.owner);
            if (!showAll && !mine && !enemy && p.id !== selected) {
                return;
            }
            const s = toScreen(p.x, p.y);
            const isSel = isSelGarrison(p.id);
            const ownerColor = p.owner >= 0 ? nation(p.owner).color : "#8b7d5a";
            if (view.s >= 1.6) {
                // Вблизи: фигурка гарнизона рядом с городом
                const fx = s[0] - (zoomed ? 20 * z : 0);
                const fy = s[1] + (zoomed ? 12 * z : 6);
                if (fx < -30 || fy < -40 || fx > cw + 30 || fy > ch + 30) {
                    return;
                }
                const k = Math.min(2, Math.max(0.8, view.s / 2.4));
                const box = drawFigure(fx, fy, p.mix, ownerColor, p.army, k, isSel, dim(p.owner));
                tokens.push({ kind: "garrison", pid: p.id, x: box.x, y: box.y, w: box.w, h: box.h });
                return;
            }
            const sy = s[1];
            if (s[0] < -30 || sy < -30 || s[0] > cw + 30 || sy > ch + 30) {
                return;
            }
            const isCap = p.owner >= 0 && nation(p.owner).capital === p.id;
            const label = (isCap ? "★ " : "") + menShort(p.army);
            const color = isSel ? "#fff3c4" : ownerColor;
            const w = drawBadge(s[0], sy, label, color, mine, dim(p.owner));
            tokens.push({ kind: "garrison", pid: p.id, x: s[0] - Math.max(w, 30) / 2, y: sy - 15, w: Math.max(w, 30), h: 30 });
        });

        // Линии снабжения: от своего войска в чужих землях до ближайшей своей области
        if (G.player >= 0) {
            const dist = C.supplyDist(G, G.player);
            const mine = G.provinces.filter(function (q) { return dist[q.id] === 0; });
            G.armies.forEach(function (a) {
                if (a.owner !== G.player || !mine.length) {
                    return;
                }
                const pr = G.provinces[G.geo.subs[a.at].region];
                if (dist[pr.id] === 0) {
                    return;
                }
                const pos = armyPos(a);
                let best = mine[0];
                let bd = Infinity;
                mine.forEach(function (q) {
                    const d = Math.hypot(q.x - pos[0], q.y - pos[1]);
                    if (d < bd) {
                        bd = d;
                        best = q;
                    }
                });
                const sup = a.sup === undefined ? 100 : a.sup;
                const s1 = toScreen(pos[0], pos[1]);
                const s2 = toScreen(best.x, best.y);
                ctx.save();
                ctx.strokeStyle = sup >= 60 ? "rgba(90,200,110,0.85)" : sup >= 30 ? "rgba(235,195,60,0.9)" : "rgba(230,80,60,0.95)";
                ctx.lineWidth = 2.2;
                ctx.setLineDash([2, 5]);
                ctx.lineCap = "round";
                ctx.beginPath();
                ctx.moveTo(s2[0], s2[1]);
                ctx.lineTo(s1[0], s1[1]);
                ctx.stroke();
                ctx.setLineDash([]);
                ctx.fillStyle = ctx.strokeStyle;
                ctx.beginPath();
                ctx.arc(s2[0], s2[1], 3.5, 0, Math.PI * 2);
                ctx.fill();
                ctx.restore();
            });
        }

        // Войска в пути
        G.armies.forEach(function (a) {
            if (!armyVisible(a)) {
                return;
            }
            const pos = armyPos(a);
            const s = toScreen(pos[0], pos[1]);
            if (s[0] < -30 || s[1] < -40 || s[0] > cw + 30 || s[1] > ch + 30) {
                return;
            }
            const isSel = isSelArmy(a.id);
            const k = Math.min(2, Math.max(0.85, view.s / 2.4));
            const ga = C.genOf(G, a);
            const box = drawFigure(s[0], s[1], a.mix, nation(a.owner).color, a.units, k, isSel, dim(a.owner), ga ? ga.level : null);
            tokens.push({ kind: "army", id: a.id, x: box.x, y: box.y, w: box.w, h: box.h });
            // Полоска снабжения: зелёная — сыты, жёлтая — запасы тают, красная — голод
            const sup = a.sup === undefined ? 100 : a.sup;
            if (sup < 100 || a.owner === G.player) {
                const bw = 22 * k;
                const bx = s[0] - bw / 2;
                const by = box.y - 5 * k;
                ctx.save();
                ctx.fillStyle = "rgba(20,16,10,0.7)";
                ctx.fillRect(bx - 1, by - 1, bw + 2, 3.5 * k + 2);
                ctx.fillStyle = sup >= 60 ? "#5bc06b" : sup >= 30 ? "#e6c040" : "#e05545";
                ctx.fillRect(bx, by, bw * sup / 100, 3.5 * k);
                ctx.restore();
            }
        });

        // Порты, торговые корабли и флоты
        const tnow = performance.now() / 1000;
        if (view.s >= 0.9) {
            G.provinces.forEach(function (p) {
                if ((!p.tport && !p.wport) || !isVisible(p.id) || !p.sea.length) {
                    return;
                }
                const pt = portSpot(p);
                const s0 = toScreen(pt.x, pt.y);
                if (s0[0] < -80 || s0[1] < -80 || s0[0] > cw + 80 || s0[1] > ch + 80) {
                    return;
                }
                const kz = Math.min(1.6, Math.max(0.7, view.s / 2.4));
                // Якорь порта: золотой у торгового, красный у военного
                const ix = s0[0] + pt.dx * 8 * view.s;
                const iy = s0[1] + pt.dy * 8 * view.s;
                const isz = 13 * kz;
                const kinds = [];
                if (p.tport) {
                    kinds.push(["anchor", "#8a5a00"]);
                }
                if (p.wport) {
                    kinds.push(["swords", "#a3271c"]);
                }
                kinds.forEach(function (kd, i) {
                    const xx = ix + (i - (kinds.length - 1) / 2) * isz * 1.1;
                    drawIco(kd[0], xx, iy, isz, "rgba(255,255,255,0.9)", 4);
                    drawIco(kd[0], xx, iy, isz, kd[1], 2);
                });
                // Торговые корабли ходят от порта в море и обратно
                const ships = p.tport ? (p.tships || 0) : 0;
                const stopped = C.blockaded(G, p);
                for (let i = 0; i < ships; i++) {
                    const phase = paused || stopped ? 0.15 + i * 0.25 : (Math.sin(tnow * 0.35 + i * 2.1 + p.id) + 1) / 2;
                    const d = 10 + phase * pt.reach;
                    const side = (i - (ships - 1) / 2) * 7;
                    const bx = pt.x + pt.dx * d - pt.dy * side;
                    const by = pt.y + pt.dy * d + pt.dx * side;
                    const sb = toScreen(bx, by);
                    drawShip(sb[0], sb[1], kz * 0.9, stopped ? "#b9b2a6" : "#fbf6e8", false);
                }
                if (ships && !paused && !stopped) {
                    needDraw = true;
                }
            });
        }
        (G.fleets || []).forEach(function (f) {
            const own = f.owner === G.player;
            if (!own && !seaVisible(f.sea) && !(f.path.length && seaVisible(f.path[0]))) {
                return;
            }
            const pos = fleetPos(f);
            const s0 = toScreen(pos[0], pos[1]);
            if (s0[0] < -40 || s0[1] < -40 || s0[0] > cw + 40 || s0[1] > ch + 40) {
                return;
            }
            const kz = Math.min(1.8, Math.max(1, view.s / 2));
            const isSelF = sel && sel.kind === "fleet" && sel.id === f.id;
            if (isSelF) {
                ctx.save();
                ctx.strokeStyle = "#fff3c4";
                ctx.lineWidth = 2;
                ctx.beginPath();
                ctx.arc(s0[0], s0[1] - 3 * kz, 16 * kz, 0, Math.PI * 2);
                ctx.stroke();
                ctx.restore();
            }
            drawShip(s0[0] - 5 * kz, s0[1], kz, nation(f.owner).color, true);
            drawShip(s0[0] + 6 * kz, s0[1] + 3 * kz, kz * 0.8, nation(f.owner).color, true);
            drawBadge(s0[0], s0[1] + 13 * kz, f.ships + " кор." + ((f.cargo || []).length && (own || seaVisible(f.sea)) ? " · войско " + menShort(C.cargoUnits(f)) : ""), isSelF ? "#fff3c4" : nation(f.owner).color, own, 1);
            tokens.push({ kind: "fleet", id: f.id, x: s0[0] - 16 * kz, y: s0[1] - 16 * kz, w: 32 * kz, h: 36 * kz });
            if (f.path.length && !paused) {
                needDraw = true;
            }
            if (own && f.path.length) {
                const pts = [pos].concat(f.path.map(function (z) { return [G.seas[z].x, G.seas[z].y]; }));
                ctx.save();
                ctx.strokeStyle = isSelF ? "#fff3c4" : "rgba(255,255,255,0.6)";
                ctx.setLineDash([5, 5]);
                ctx.lineWidth = 1.6;
                ctx.beginPath();
                pts.forEach(function (q, i) {
                    const sq = toScreen(q[0], q[1]);
                    if (i) {
                        ctx.lineTo(sq[0], sq[1]);
                    } else {
                        ctx.moveTo(sq[0], sq[1]);
                    }
                });
                ctx.stroke();
                ctx.restore();
            }
        });

        // Рамка выделения мышкой
        if (box && box.active) {
            const r = els.canvas.getBoundingClientRect();
            const bx = Math.min(box.x0, box.x1) - r.left;
            const by = Math.min(box.y0, box.y1) - r.top;
            const bw = Math.abs(box.x1 - box.x0);
            const bh = Math.abs(box.y1 - box.y0);
            ctx.save();
            ctx.fillStyle = "rgba(255,243,196,0.12)";
            ctx.fillRect(bx, by, bw, bh);
            ctx.strokeStyle = "rgba(255,243,196,0.95)";
            ctx.lineWidth = 1.5;
            ctx.setLineDash([6, 4]);
            ctx.strokeRect(bx + 0.5, by + 0.5, bw, bh);
            ctx.restore();
        }

        // Вспышки сражений
        const now = performance.now();
        fx = fx.filter(function (f) { return now - f.t < 1800; });
        fx.forEach(function (f) {
            const s = toScreen(f.x, f.y);
            const k = (now - f.t) / 1800;
            ctx.save();
            ctx.globalAlpha = 1 - k;
            ctx.strokeStyle = f.mine ? "#ffef9a" : "#ff6b5a";
            ctx.lineWidth = 3;
            ctx.beginPath();
            ctx.arc(s[0], s[1], 8 + k * 26, 0, Math.PI * 2);
            ctx.stroke();
            ctx.lineWidth = 2.5;
            ctx.strokeStyle = "#fff";
            ctx.beginPath();
            ctx.moveTo(s[0] - 6, s[1] - 6);
            ctx.lineTo(s[0] + 6, s[1] + 6);
            ctx.moveTo(s[0] + 6, s[1] - 6);
            ctx.lineTo(s[0] - 6, s[1] + 6);
            ctx.stroke();
            ctx.restore();
        });
    }

    /* =====================================================
       КАРТА: ДВИЖЕНИЕ И ПРИБЛИЖЕНИЕ
       ===================================================== */

    function resizeCanvas() {
        const rect = els.mapWrap.getBoundingClientRect();
        const dpr = dprNow();
        els.canvas.width = Math.max(1, Math.round(rect.width * dpr));
        els.canvas.height = Math.max(1, Math.round(rect.height * dpr));
        els.canvas.style.width = rect.width + "px";
        els.canvas.style.height = rect.height + "px";
        clampView();
        draw();
    }

    function fitView() {
        if (!G) {
            return;
        }
        const rect = els.mapWrap.getBoundingClientRect();
        const s = Math.min(rect.width / G.geo.W, rect.height / G.geo.H);
        view.s = s;
        view.tx = (rect.width - G.geo.W * s) / 2;
        view.ty = (rect.height - G.geo.H * s) / 2;
        draw();
    }

    function startView(pid) {
        fitView();
        if (!isPhone()) {
            return;
        }
        const rect = els.mapWrap.getBoundingClientRect();
        view.s = Math.max(view.s, Math.min(rect.height / G.geo.H, view.s * 2.2));
        if (pid >= 0) {
            const p = G.provinces[pid];
            view.tx = rect.width / 2 - p.x * view.s;
            view.ty = rect.height / 2 - p.y * view.s;
        } else {
            view.tx = (rect.width - G.geo.W * view.s) / 2;
            view.ty = (rect.height - G.geo.H * view.s) / 2;
        }
        clampView();
        draw();
    }

    function keepVisible(pid) {
        const rect = els.mapWrap.getBoundingClientRect();
        let bottom = rect.height;
        if (isPhone() && !els.side.hidden) {
            bottom = els.side.getBoundingClientRect().top - rect.top;
        }
        const p = G.provinces[pid];
        const sy = p.y * view.s + view.ty;
        const sx = p.x * view.s + view.tx;
        if (sy < 30 || sy > bottom - 30 || sx < 20 || sx > rect.width - 20) {
            view.tx = rect.width / 2 - p.x * view.s;
            view.ty = Math.max(40, bottom / 2) - p.y * view.s;
            draw();
        }
    }

    function centerOn(pid, zoomIn) {
        const rect = els.mapWrap.getBoundingClientRect();
        const p = G.provinces[pid];
        if (zoomIn && view.s < 1.4) {
            view.s = Math.min(2, Math.max(1.4, view.s));
        }
        view.tx = rect.width / 2 - p.x * view.s;
        view.ty = rect.height / 2 - p.y * view.s;
        clampView();
        draw();
        keepVisible(pid);
    }

    function minScale() {
        const rect = els.mapWrap.getBoundingClientRect();
        return Math.min(rect.width / G.geo.W, rect.height / G.geo.H) * 0.8;
    }

    function clampView() {
        if (!G) {
            return;
        }
        const rect = els.mapWrap.getBoundingClientRect();
        view.s = Math.max(minScale(), Math.min(16, view.s));
        const w = G.geo.W * view.s;
        const h = G.geo.H * view.s;
        const pad = 80;
        view.tx = Math.min(rect.width - pad, Math.max(pad - w, view.tx));
        view.ty = Math.min(rect.height - pad, Math.max(pad - h, view.ty));
    }

    function zoomAt(factor, sx, sy) {
        const old = view.s;
        view.s = Math.max(minScale(), Math.min(16, view.s * factor));
        const k = view.s / old;
        view.tx = sx - (sx - view.tx) * k;
        view.ty = sy - (sy - view.ty) * k;
        clampView();
        draw();
    }

    function provinceAt(clientX, clientY) {
        const rect = els.canvas.getBoundingClientRect();
        const x = Math.floor((clientX - rect.left - view.tx) / view.s);
        const y = Math.floor((clientY - rect.top - view.ty) / view.s);
        if (x < 0 || y < 0 || x >= G.geo.W || y >= G.geo.H) {
            return { prov: -1, sea: -1, sub: -1 };
        }
        const i = y * G.geo.W + x;
        return { prov: G.geo.provOf[i], sea: G.geo.seaOf[i], sub: G.geo.subOf[i] };
    }

    // Пальцем трудно попасть в маленькую фигурку, поэтому вокруг неё есть запас
    let touchInput = false;

    function tokenAt(clientX, clientY, pad) {
        const rect = els.canvas.getBoundingClientRect();
        const x = clientX - rect.left;
        const y = clientY - rect.top;
        // Войска в пути рисуются поверх, их проверяем первыми
        for (let i = tokens.length - 1; i >= 0; i--) {
            const t = tokens[i];
            if (x >= t.x && x <= t.x + t.w && y >= t.y && y <= t.y + t.h) {
                return t;
            }
        }
        const m = pad === undefined ? (touchInput ? 18 : 8) : pad;
        if (!m) {
            return null;
        }
        let best = null;
        let bd = m;
        for (let i = tokens.length - 1; i >= 0; i--) {
            const t = tokens[i];
            const dx = Math.max(t.x - x, 0, x - (t.x + t.w));
            const dy = Math.max(t.y - y, 0, y - (t.y + t.h));
            const d = Math.hypot(dx, dy);
            if (d < bd) {
                bd = d;
                best = t;
            }
        }
        return best;
    }

    function ownToken(t) {
        if (!t || mode !== "play") {
            return false;
        }
        if (t.kind === "army") {
            const a = armyById(t.id);
            return Boolean(a && a.owner === G.player);
        }
        return t.kind === "garrison" && G.provinces[t.pid].owner === G.player && G.provinces[t.pid].army > 0;
    }

    // Перетаскивание: зажать своё войско и вести к цели, отпустить — войско идёт туда
    let armDrag = null;

    const pointers = new Map();
    let dragMoved = false;
    let box = null;         // рамка выделения: {x0, y0, x1, y1, active}
    let shiftClick = false;
    let pinchDist = 0;
    let downAt = null;

    els.canvas.addEventListener("contextmenu", function (e) {
        e.preventDefault();
    });

    els.canvas.addEventListener("pointerdown", function (e) {
        try {
            els.canvas.setPointerCapture(e.pointerId);
        } catch (err) {}
        touchInput = e.pointerType !== "mouse";
        pointers.set(e.pointerId, { x: e.clientX, y: e.clientY, button: e.button });
        armDrag = null;
        if (pointers.size === 1) {
            dragMoved = false;
            downAt = { x: e.clientX, y: e.clientY, button: e.button };
            if (G && mode === "play" && !buildView && e.button === 0 && !e.shiftKey) {
                const t = tokenAt(e.clientX, e.clientY);
                if (ownToken(t)) {
                    armDrag = { tok: t, active: false };
                }
            }
            // На ПК левая кнопка тянет рамку выделения, карту двигает правая или средняя
            box = e.pointerType === "mouse" && e.button === 0 && mode === "play" ?
                { x0: e.clientX, y0: e.clientY, x1: e.clientX, y1: e.clientY, active: false } : null;
        } else if (pointers.size === 2) {
            box = null;
            if (armDrag && armDrag.active) {
                clearSel();
            }
            armDrag = null;
            const pts = Array.from(pointers.values());
            pinchDist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
            dragMoved = true;
        }
    });

    els.canvas.addEventListener("pointermove", function (e) {
        const prev = pointers.get(e.pointerId);
        if (!G) {
            return;
        }
        if (!prev) {
            if (e.pointerType === "mouse") {
                updateHover(e.clientX, e.clientY);
            }
            return;
        }
        const cur = { x: e.clientX, y: e.clientY, button: prev.button };
        pointers.set(e.pointerId, cur);
        if (pointers.size === 1) {
            if (downAt && Math.hypot(cur.x - downAt.x, cur.y - downAt.y) > (touchInput ? 10 : 6)) {
                dragMoved = true;
            }
            if (armDrag) {
                if (dragMoved && !armDrag.active) {
                    armDrag.active = true;
                    box = null;
                    beginArmDrag(armDrag.tok);
                }
                if (armDrag.active) {
                    hoverThrottle = 0;
                    updateHover(cur.x, cur.y);
                    dragPoint = { x: cur.x, y: cur.y };
                    draw();
                }
                return;
            }
            if (box) {
                box.x1 = cur.x;
                box.y1 = cur.y;
                if (dragMoved) {
                    box.active = true;
                    draw();
                }
            } else if (dragMoved) {
                view.tx += cur.x - prev.x;
                view.ty += cur.y - prev.y;
                clampView();
                draw();
            }
        } else if (pointers.size === 2) {
            const pts = Array.from(pointers.values());
            const dist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
            const rect = els.canvas.getBoundingClientRect();
            const mx = (pts[0].x + pts[1].x) / 2 - rect.left;
            const my = (pts[0].y + pts[1].y) / 2 - rect.top;
            if (pinchDist > 0) {
                zoomAt(dist / pinchDist, mx, my);
            }
            pinchDist = dist;
        }
    });

    function endPointer(e) {
        if (!pointers.has(e.pointerId)) {
            return;
        }
        pointers.delete(e.pointerId);
        if (pointers.size === 0) {
            shiftClick = Boolean(e.shiftKey);
            if (armDrag && armDrag.active) {
                const d = armDrag;
                armDrag = null;
                dragPoint = null;
                if (e.type === "pointerup" && G) {
                    finishArmDrag(d, e.clientX, e.clientY);
                } else {
                    draw();
                }
                box = null;
                pinchDist = 0;
                downAt = null;
                return;
            }
            armDrag = null;
            if (box && box.active && G && e.type === "pointerup") {
                finishBox(e.shiftKey);
            } else if (!dragMoved && G && e.type === "pointerup") {
                onMapClick(e.clientX, e.clientY, Boolean(downAt && downAt.button === 2));
            }
            if (box) {
                box = null;
                draw();
            }
            pinchDist = 0;
            downAt = null;
        }
    }

    els.canvas.addEventListener("pointerup", endPointer);
    els.canvas.addEventListener("pointercancel", endPointer);
    els.canvas.addEventListener("pointerleave", function () {
        if (hoverPid >= 0) {
            hoverPid = -1;
            hoverRoute = null;
            draw();
        }
    });

    els.canvas.addEventListener("wheel", function (e) {
        if (!G) {
            return;
        }
        e.preventDefault();
        const rect = els.canvas.getBoundingClientRect();
        zoomAt(e.deltaY < 0 ? 1.15 : 1 / 1.15, e.clientX - rect.left, e.clientY - rect.top);
    }, { passive: false });

    $("zoomIn").addEventListener("click", function () {
        const r = els.canvas.getBoundingClientRect();
        zoomAt(1.3, r.width / 2, r.height / 2);
    });
    $("zoomOut").addEventListener("click", function () {
        const r = els.canvas.getBoundingClientRect();
        zoomAt(1 / 1.3, r.width / 2, r.height / 2);
    });
    $("zoomFit").addEventListener("click", fitView);

    window.addEventListener("resize", function () {
        resizeCanvas();
    });

    /* =====================================================
       ВЫБОР ВОЙСКА И ПОХОД
       ===================================================== */

    // Выбранные войска: одно (army / garrison) или группа рамкой (group)
    function selArmyIds() {
        if (!sel) {
            return [];
        }
        return sel.kind === "army" ? [sel.id] : sel.kind === "group" ? sel.armies : [];
    }

    function selPids() {
        if (!sel) {
            return [];
        }
        return sel.kind === "garrison" ? [sel.pid] : sel.kind === "group" ? sel.pids : [];
    }

    function isSelArmy(id) {
        return selArmyIds().indexOf(id) >= 0;
    }

    function isSelGarrison(pid) {
        return selPids().indexOf(pid) >= 0;
    }

    // Город держит стража, поэтому в поход уходит весь гарнизон
    function garrisonSend(pid) {
        return Math.max(1, G.provinces[pid].army);
    }

    // Самое крупное войско группы: по нему считаем путь и дни под курсором
    function leadSel() {
        if (!sel || sel.kind !== "group") {
            return sel;
        }
        let best = null;
        let size = -1;
        sel.armies.forEach(function (id) {
            const a = armyById(id);
            if (a && a.units > size) {
                size = a.units;
                best = { kind: "army", id: id };
            }
        });
        sel.pids.forEach(function (pid) {
            const n = garrisonSend(pid);
            if (n > size) {
                size = n;
                best = { kind: "garrison", pid: pid, count: n };
            }
        });
        return best;
    }

    // Путь, дни и шансы до мелкой провинции dest (для подсказки под курсором)
    function routeFor(dest) {
        const sel = leadSel();
        if (!sel || dest < 0 || sel.kind === "fleet") {
            return null;
        }
        const S = G.geo.subs;
        let from;
        let units;
        let mix;
        let extra = 0;
        if (sel.kind === "garrison") {
            from = G.provinces[sel.pid].city;
            units = sel.count;
            mix = G.provinces[sel.pid].mix;
        } else {
            const a = armyById(sel.id);
            if (!a) {
                return null;
            }
            from = a.path.length ? a.path[0] : a.at;
            units = a.units;
            mix = a.mix;
            extra = a.path.length ? Math.max(0, Math.round(a.edge - a.prog)) : 0;
        }
        if (dest === from && sel.kind === "garrison") {
            return null;
        }
        const r = from === dest ? { path: [], days: 0, sea: [] } : C.findPath(G, G.player, from, dest, mix);
        const sb = S[dest];
        const t = G.provinces[sb.region];
        if (!r) {
            return { path: [], bad: true, label: t.owner >= 0 && t.owner !== G.player ? "Нет войны с ними" : "Не пройти" };
        }
        const gold = C.pathSeaCost(units, r);
        let label = moveText(r.days + extra);
        if (!isVisible(t.id)) {
            label += " · в тумане";
        } else if (t.owner !== G.player) {
            if (sb.kind === "city") {
                const o = C.oddsLabel(units * C.armyBonus(G, G.player) * C.mixAtk(mix) * C.counter(mix, t.mix) * (r.sea.length ? C.landingMult(G, G.player, t.id) : 1) / Math.max(0.5, C.defenseOf(G, t)));
                label += " · штурм: " + o.text.toLowerCase();
            } else {
                label += " · занять";
            }
        }
        if (gold) {
            label += " · море " + moneyShort(gold);
        }
        const far = C.supplyDist(G, G.player)[t.id];
        if (far >= 2) {
            label += " · без снабжения";
        }
        return { path: r.path, days: r.days + extra, gold: gold, label: label, bad: gold > me().gold };
    }

    let hoverThrottle = 0;
    function updateHover(cx, cy) {
        if (!sel || mode !== "play") {
            return;
        }
        const now = performance.now();
        if (now - hoverThrottle < 60) {
            return;
        }
        hoverThrottle = now;
        const tok = tokenAt(cx, cy);
        const pid = tok ? (tok.kind === "garrison" ? G.provinces[tok.pid].city : -1) : provinceAt(cx, cy).sub;
        if (pid !== hoverPid) {
            hoverPid = pid;
            hoverRoute = pid >= 0 ? routeFor(pid) : null;
            draw();
        }
    }

    // Своё войско в городе: выводим всё в поле одной армией и сразу выбираем (без вопроса «сколько»)
    function selectGarrison(pid) {
        const p = G.provinces[pid];
        if (p.army <= 0) {
            return;
        }
        if (p.owner === G.player) {
            const r = C.musterArmy(G, G.player, pid);
            if (r.ok) {
                selectArmy(r.army.id);
                draw();
                return;
            }
        }
        sel = { kind: "garrison", pid: pid, count: p.army > 1 ? p.army - 1 : 1 };
        selected = -1;
        hoverRoute = null;
        hoverPid = -1;
        paintHighlight();
        showProvince(pid);
        showMoveHint();
    }

    function selectArmy(id) {
        const a = armyById(id);
        if (!a) {
            return;
        }
        selected = -1;
        if (a.owner === G.player) {
            sel = { kind: "army", id: id };
            showMoveHint();
        } else {
            clearSel();
        }
        paintHighlight();
        showArmy(id);
    }

    let dragPoint = null;

    function beginArmDrag(tok) {
        // Тянем войско из выбранной группы: идёт вся группа
        if (tok.kind === "army" && sel && sel.kind === "group" && sel.armies.indexOf(tok.id) >= 0) {
            return;
        }
        if (tok.kind === "army") {
            if (!(sel && sel.kind === "army" && sel.id === tok.id)) {
                selectArmy(tok.id);
            }
        } else {
            selectGarrison(tok.pid);
        }
        els.hint.hidden = false;
        els.hint.textContent = "Ведите к цели и отпустите.";
    }

    function finishArmDrag(d, cx, cy) {
        if (!sel) {
            draw();
            return;
        }
        const tok = tokenAt(cx, cy, 0);
        const hit = provinceAt(cx, cy);
        const dest = tok && tok.kind === "garrison" ? G.provinces[tok.pid].city : hit.sub;
        const from = d.tok.kind === "garrison" ? G.provinces[d.tok.pid].city : -1;
        if (dest >= 0 && dest !== from) {
            orderTo(dest);
            if (sel) {
                showMoveHint();
            }
        } else {
            showMoveHint();
            draw();
        }
    }

    function clearSel() {
        els.game.classList.remove("g-moving");
        sel = null;
        hoverRoute = null;
        hoverPid = -1;
        els.hint.hidden = true;
        draw();
    }

    function showMoveHint() {
        els.game.classList.add("g-moving");
        els.hint.innerHTML = (isPhone() ? "Нажмите, куда идти, или перетащите войско пальцем." : "Нажмите на карту, куда идти (или правой кнопкой мыши). Войско можно и перетащить мышью.") +
            " <button class='g-btn' id='cancelMoveBtn' type='button'>Отмена</button>";
        els.hint.hidden = false;
        $("cancelMoveBtn").addEventListener("click", function () {
            const wasGarrison = sel && sel.kind === "garrison" ? sel.pid : -1;
            clearSel();
            paintHighlight();
            if (wasGarrison >= 0) {
                showProvince(wasGarrison);
            }
        });
    }

    function orderTo(dest) {
        if (sel.kind === "group") {
            orderGroup(dest);
            return;
        }
        const sb = G.geo.subs[dest];
        const t = G.provinces[sb.region];
        let res;
        let armyId;
        if (sel.kind === "garrison") {
            if (dest === t.city && sb.region === sel.pid) {
                return;
            }
            res = C.orderMarch(G, G.player, sel.pid, sel.count, dest);
            if (res.ok) {
                armyId = res.army.id;
            }
        } else {
            armyId = sel.id;
            res = C.redirectArmy(G, sel.id, dest);
        }
        if (!res.ok) {
            toast(res.why);
            return;
        }
        const own = t.owner === G.player;
        const what = own ? "Войско идёт в " : sb.kind === "city" ? "Штурм города " : "Поход на ";
        toast(what + sb.name + ": " + moveText(res.days) + (res.gold ? ", перевозка " + money(res.gold) : "") + ".");
        // Приказ отдан: выбор снимается, мышка больше не ведёт войско
        clearSel();
        updateHud();
        paintHighlight();
        showArmy(armyId);
        save();
    }

    // Отправить всю группу в одну точку. mergeWith: id войска, с которым надо слиться на месте
    function sendGroup(dest, armies, pids, mergeWith) {
        let ok = 0;
        let why = "";
        let days = 0;
        armies.forEach(function (id) {
            const a = armyById(id);
            if (!a) {
                return;
            }
            const r = !a.path.length && a.at === dest ? { ok: true, days: 0 } : C.redirectArmy(G, id, dest);
            if (r.ok) {
                ok++;
                days = Math.max(days, r.days);
                if (mergeWith !== undefined && id !== mergeWith) {
                    a.mergeWith = mergeWith;
                }
            } else {
                why = r.why;
            }
        });
        pids.forEach(function (pid) {
            const p = G.provinces[pid];
            if (p.owner !== G.player || p.army <= 0 || p.city === dest) {
                return;
            }
            const r = C.orderMarch(G, G.player, pid, garrisonSend(pid), dest);
            if (r.ok) {
                ok++;
                days = Math.max(days, r.days);
                if (mergeWith !== undefined) {
                    r.army.mergeWith = mergeWith;
                }
            } else {
                why = r.why;
            }
        });
        return { ok: ok, why: why, days: days };
    }

    function orderGroup(dest) {
        const sb = G.geo.subs[dest];
        const res = sendGroup(dest, sel.armies.slice(), sel.pids.slice());
        if (!res.ok) {
            toast(res.why || "Туда не пройти.");
            return;
        }
        toast("Войск в походе: " + res.ok + " → " + sb.name + ", до " + moveText(res.days) + "." + (res.why ? " Не все смогли: " + res.why : ""));
        clearSel();
        updateHud();
        paintHighlight();
        closeSide();
        save();
    }

    // Объединить выбранные войска в одну армию
    function mergeSelected() {
        if (!sel || sel.kind !== "group") {
            return;
        }
        let armies = sel.armies.slice();
        const pids = sel.pids.slice();
        const now = C.mergeArmies(G, G.player, armies);
        armies = armies.filter(function (id) { return armyById(id); });
        if (pids.length) {
            // Есть гарнизон: собираемся в городе самого большого, там войска сольются сами
            const main = pids.slice().sort(function (a, b) { return G.provinces[b].army - G.provinces[a].army; })[0];
            const dest = G.provinces[main].city;
            const res = sendGroup(dest, armies, pids.filter(function (p) { return p !== main; }));
            toast(res.ok ? "Войска идут на соединение в " + G.provinces[main].name + ": " + moveText(res.days) + "." : (now ? "Войска объединены." : res.why || "Объединять нечего."));
            clearSel();
            paintHighlight();
            showProvince(main);
        } else if (armies.length > 1) {
            // Все в поле: собираемся у самого большого войска
            const main = armies.map(armyById).sort(function (a, b) { return b.units - a.units; })[0];
            const dest = main.path.length ? main.path[main.path.length - 1] : main.at;
            const res = sendGroup(dest, armies.filter(function (id) { return id !== main.id; }), [], main.id);
            toast(res.ok ? "Войска идут на соединение: " + moveText(res.days) + "." : res.why || "Объединить не вышло.");
            clearSel();
            paintHighlight();
            showArmy(main.id);
        } else {
            toast(now ? "Войска объединены в одну армию." : "Выберите хотя бы два войска.");
            clearSel();
            paintHighlight();
            if (armies.length) {
                showArmy(armies[0]);
            }
        }
        updateHud();
        draw();
        save();
    }

    // Сделать группу из войск и гарнизонов (рамкой, Shift+клик, «Все армии»)
    function setGroup(armies, pids) {
        armies = armies.filter(function (id, i) { return armies.indexOf(id) === i; });
        pids = pids.filter(function (id, i) { return pids.indexOf(id) === i; });
        hoverRoute = null;
        hoverPid = -1;
        selected = -1;
        if (armies.length + pids.length === 0) {
            clearSel();
            paintHighlight();
            return;
        }
        if (armies.length === 1 && !pids.length) {
            selectArmy(armies[0]);
            return;
        }
        if (pids.length === 1 && !armies.length) {
            selectGarrison(pids[0]);
            return;
        }
        sel = { kind: "group", armies: armies, pids: pids };
        paintHighlight();
        showGroup();
        showMoveHint();
        draw();
    }

    // Убрать из группы погибшие и слившиеся войска
    function pruneGroup() {
        const armies = sel.armies.filter(function (id) { return armyById(id); });
        const pids = sel.pids.filter(function (pid) { return G.provinces[pid].owner === G.player && G.provinces[pid].army > 0; });
        if (armies.length !== sel.armies.length || pids.length !== sel.pids.length) {
            setGroup(armies, pids);
        }
    }

    function finishBox(add) {
        const r = els.canvas.getBoundingClientRect();
        const x0 = Math.min(box.x0, box.x1) - r.left;
        const y0 = Math.min(box.y0, box.y1) - r.top;
        const x1 = Math.max(box.x0, box.x1) - r.left;
        const y1 = Math.max(box.y0, box.y1) - r.top;
        const armies = add ? selArmyIds().slice() : [];
        const pids = add ? selPids().slice() : [];
        tokens.forEach(function (t) {
            if (t.x + t.w < x0 || t.x > x1 || t.y + t.h < y0 || t.y > y1) {
                return;
            }
            if (t.kind === "army") {
                const a = armyById(t.id);
                if (a && a.owner === G.player) {
                    armies.push(t.id);
                }
            } else if (t.kind === "garrison" && G.provinces[t.pid].owner === G.player) {
                pids.push(t.pid);
            }
        });
        if (!armies.length && !pids.length) {
            if (!add) {
                clearSel();
                paintHighlight();
            }
            return;
        }
        setGroup(armies, pids);
    }

    // Shift+клик: добавить войско к выбору или убрать из него
    function toggleInGroup(tok) {
        const armies = selArmyIds().slice();
        const pids = selPids().slice();
        if (tok.kind === "army") {
            const i = armies.indexOf(tok.id);
            if (i >= 0) {
                armies.splice(i, 1);
            } else {
                armies.push(tok.id);
            }
        } else {
            const i = pids.indexOf(tok.pid);
            if (i >= 0) {
                pids.splice(i, 1);
            } else {
                pids.push(tok.pid);
            }
        }
        setGroup(armies, pids);
    }

    function selectAllArmies() {
        if (mode !== "play") {
            return;
        }
        const armies = G.armies.filter(function (a) { return a.owner === G.player; }).map(function (a) { return a.id; });
        if (!armies.length) {
            toast("Войск в поле нет. Гарнизоны в городах можно выделить рамкой: зажмите левую кнопку мыши и протяните.");
            return;
        }
        setGroup(armies, []);
    }

    function showGroup() {
        if (!sel || sel.kind !== "group") {
            return;
        }
        let units = 0;
        sel.armies.forEach(function (id) {
            const a = armyById(id);
            if (a) {
                units += a.units;
            }
        });
        sel.pids.forEach(function (pid) {
            units += garrisonSend(pid);
        });
        let html = row("Войск в поле", sel.armies.length);
        if (sel.pids.length) {
            html += row("Гарнизонов", sel.pids.length + " (в городе остаётся по 1 отряду)");
        }
        html += row("Всего", men(units));
        html += '<p class="g-note">Нажмите на карту, куда идти: пойдут все выбранные войска. «Объединить» соберёт их в одну армию у самого большого войска.</p>';
        html += '<div class="g-actions">' +
            '<button class="g-btn g-primary" data-act="merge">Объединить в одну армию</button>' +
            '<button class="g-btn" data-act="unselect">Снять выбор</button></div>';
        openSide("group", "Выбрано войск: " + (sel.armies.length + sel.pids.length), html);
    }

    /* =====================================================
       НАЖАТИЕ НА КАРТУ
       ===================================================== */

    function onMapClick(cx, cy, right) {
        const tok = tokenAt(cx, cy);
        const hit = provinceAt(cx, cy);
        if (mode === "pick") {
            const pid = tok && tok.kind === "garrison" ? tok.pid : hit.prov;
            pickNation = pid >= 0 && G.provinces[pid].owner >= 0 ? G.provinces[pid].owner : -1;
            setSpot(pickNation);
            showPickPanel();
            return;
        }
        if (mode !== "play") {
            return;
        }
        // Режим «Стройки»: нажатие на свою область открывает её стройки
        if (buildView) {
            const bp = hit.prov;
            if (bp >= 0 && G.provinces[bp].owner === G.player) {
                selected = bp;
                paintHighlight();
                showProvince(bp);
            }
            return;
        }
        // Флот: выбрать свой или посмотреть чужой
        if (tok && !right && tok.kind === "fleet") {
            const f = fleetById(tok.id);
            if (f && f.owner === G.player) {
                clearSel();
                sel = { kind: "fleet", id: f.id };
                els.hint.innerHTML = ((f.cargo || []).length ? "Нажмите на море, куда плыть, или на берег, чтобы высадить десант." : "Нажмите на море, куда плыть.") +
                    " <button class='g-btn' id='cancelMoveBtn' type='button'>Отмена</button>";
                els.hint.hidden = false;
                $("cancelMoveBtn").addEventListener("click", function () {
                    clearSel();
                });
            }
            showFleet(tok.id);
            draw();
            return;
        }
        // Выбран флот: плывём в море, куда нажали
        if (sel && sel.kind === "fleet") {
            const fid = sel.id;
            const fl = fleetById(fid);
            if (hit.sea >= 0) {
                const r = C.moveFleet(G, G.player, fid, hit.sea);
                toast(r.ok ? "Флот плывёт в " + G.seas[hit.sea].name + ": " + hoursText(r.hours) + "." : r.why);
                save();
            } else if (fl && (fl.cargo || []).length && hit.prov >= 0) {
                const r = C.disembark(G, G.player, fid, hit.prov);
                if (r.ok) {
                    sfx("battle");
                    toast(r.landed ? "Десант высадился в " + G.provinces[hit.prov].name + ": " + men(r.landed) : "Десант разбит при высадке.");
                    refreshFog();
                    paintDirty();
                    updateHud();
                    save();
                } else {
                    toast(r.why);
                }
            } else {
                toast("Флот плавает только по морю.");
            }
            clearSel();
            showFleet(fid);
            return;
        }
        // Shift+клик по своему войску: добавить к выбору или убрать
        if (shiftClick && tok && !right && ((tok.kind === "army" && armyById(tok.id) && armyById(tok.id).owner === G.player) ||
            (tok.kind === "garrison" && G.provinces[tok.pid].owner === G.player))) {
            toggleInGroup(tok);
            return;
        }
        // Войско в пути: выбрать (своё) или посмотреть (чужое)
        if (tok && !right && tok.kind === "army") {
            selectArmy(tok.id);
            return;
        }
        // Своё войско в провинции: выбрать, если ещё ничего не выбрано
        if (tok && !right && tok.kind === "garrison" && G.provinces[tok.pid].owner === G.player) {
            if (sel && sel.kind === "garrison" && sel.pid === tok.pid) {
                clearSel();
                paintHighlight();
                showProvince(tok.pid);
                return;
            }
            if (!sel) {
                selectGarrison(tok.pid);
                return;
            }
        }
        // Выбрано войско: идём туда
        if (sel) {
            const dest = tok && tok.kind === "garrison" ? G.provinces[tok.pid].city : hit.sub;
            if (dest >= 0) {
                orderTo(dest);
            } else {
                clearSel();
                paintHighlight();
            }
            return;
        }
        if (right) {
            return;
        }
        // Открыта дипломатия: нажатие на видимую чужую страну сразу открывает дипломатию с ней
        if (sidePanel === "diplomacy" || sidePanel === "nation") {
            const dp = tok && tok.kind === "garrison" ? tok.pid : hit.prov;
            const owner = dp >= 0 ? shownOwner(dp) : -1;
            if (owner >= 0 && owner !== G.player && nation(owner) && nation(owner).alive && diploVisible(owner)) {
                openSide("nation", nation(owner).name, renderNation(owner), owner);
                return;
            }
        }
        const pid = tok && tok.kind === "garrison" ? tok.pid : hit.prov;
        if (pid >= 0) {
            selectedSub = tok && tok.kind === "garrison" ? G.provinces[pid].city : hit.sub;
            selectProvince(pid);
        } else if (hit.sea >= 0) {
            selected = -1;
            paintHighlight();
            openSide("sea", G.seas[hit.sea].name, renderSea(hit.sea));
        } else {
            selected = -1;
            paintHighlight();
        }
    }

    function selectProvince(pid) {
        selected = pid;
        paintHighlight();
        showProvince(pid);
    }

    /* =====================================================
       БОКОВАЯ ПАНЕЛЬ
       ===================================================== */

    let sideHtml = "";
    let sidePressed = false;

    // История боковой панели: если из панели открыли другую (страну из списка,
    // провинцию из строек), «← Назад» вернёт к прежней
    let sideHistory = [];
    let sideClickAt = 0;
    let sideRestoring = false;
    els.side.addEventListener("click", function (e) {
        if (!e.target.closest("#sideBack") && !e.target.closest("#sideClose")) {
            sideClickAt = Date.now();
        }
    }, true);

    function sideBackUpdate() {
        const b = $("sideBack");
        if (b) {
            b.hidden = !sideHistory.length || els.side.hidden;
        }
    }

    function sideGoBack() {
        const prev = sideHistory.pop();
        if (!prev) {
            closeSide();
            return;
        }
        sidePanel = prev.kind;
        sideArg = prev.arg;
        sideHtml = "";
        sideRestoring = true;
        try {
            if (prev.kind === "diplomacy" || prev.kind === "realm" || prev.kind === "chronicle") {
                openPanel(prev.kind);
            } else {
                refreshSide(true);
            }
        } finally {
            sideRestoring = false;
        }
        sideBackUpdate();
    }

    function openSide(kind, title, html, arg) {
        const a = arg === undefined ? -1 : arg;
        const same = sidePanel === kind && sideArg === a;
        if (!same && !sideRestoring) {
            if (sidePanel && !els.side.hidden && Date.now() - sideClickAt < 400 && sidePanel !== "pick") {
                sideHistory.push({ kind: sidePanel, arg: sideArg });
                if (sideHistory.length > 20) {
                    sideHistory.shift();
                }
            } else {
                sideHistory = [];
            }
        }
        const keepScroll = same ? els.sideBody.scrollTop : 0;
        sidePanel = kind;
        sideArg = a;
        els.sideTitle.textContent = title;
        // То же самое не перерисовываем: так не сбиваются нажатия
        if (!(same && html === sideHtml && !els.side.hidden)) {
            els.sideBody.innerHTML = html;
            sideHtml = html;
        }
        const wasHidden = els.side.hidden;
        els.side.hidden = false;
        setTimeout(sideBackUpdate, 0);
        els.sideBody.scrollTop = keepScroll;
        els.game.classList.add("side-open");
        // Режим «Стройки»: остаётся, пока смотрим свои области
        const wasBuild = buildView;
        buildView = kind === "build" || (buildView && kind === "province");
        if (wasBuild !== buildView) {
            draw();
        }
        const btnKind = kind === "army-list" ? "army" : kind;
        document.querySelectorAll("[data-panel]").forEach(function (b) {
            b.classList.toggle("active", b.getAttribute("data-panel") === btnKind || (buildView && b.getAttribute("data-panel") === "build"));
        });
        // Подсветка страны: в дипломатии, у своей державы и при выборе страны
        if (kind === "nation") {
            setSpot(a);
        } else if (kind === "realm") {
            setSpot(G.player);
        } else if (kind !== "pick") {
            setSpot(-1);
        }
        if (wasHidden) {
            resizeCanvas();
        }
    }

    function closeSide() {
        sideHistory = [];
        sideBackUpdate();
        if (buildView) {
            buildView = false;
            draw();
        }
        sidePanel = null;
        sideArg = -1;
        els.side.hidden = true;
        els.game.classList.remove("side-open");
        document.querySelectorAll("[data-panel]").forEach(function (b) {
            b.classList.remove("active");
        });
        setSpot(-1);
        if (mode === "play") {
            selected = -1;
            clearSel();
            paintHighlight();
        }
        resizeCanvas();
    }

    els.sideClose.addEventListener("click", closeSide);
    $("sideBack").addEventListener("click", function () {
        sfx("click");
        sideGoBack();
    });

    els.sideBody.addEventListener("click", function (e) {
        const b = e.target.closest("[data-act]");
        if (!b || b.disabled) {
            return;
        }
        handleAction(b.getAttribute("data-act"), b.getAttribute("data-arg"));
    });

    els.sideBody.addEventListener("input", function (e) {
        if (e.target.id === "sendRange" && sel && sel.kind === "garrison") {
            sel.count = Number(e.target.value);
            $("sendCount").textContent = sel.count;
            if (hoverPid >= 0) {
                hoverRoute = routeFor(hoverPid);
                draw();
            }
        }
    });

    function row(label, value) {
        return '<div class="g-row"><span>' + esc(label) + "</span><b>" + value + "</b></div>";
    }

    function relText(r) {
        const tone = r >= 50 ? "good" : r >= 10 ? "ok" : r > -30 ? "warn" : "bad";
        return '<span class="g-rel ' + tone + '">' + (r > 0 ? "+" : "") + r + "</span>";
    }

    function statusChips(a, b) {
        const chips = [];
        if (C.atWar(G, a, b)) {
            chips.push('<span class="g-chip bad">Война</span>');
        }
        if (C.allied(G, a, b)) {
            chips.push('<span class="g-chip good">Союз</span>');
        }
        if (C.napUntil(G, a, b) > G.turn) {
            chips.push('<span class="g-chip">Пакт до ' + (G.startYear + C.napUntil(G, a, b)) + "</span>");
        }
        if (C.truceUntil(G, a, b) > G.turn) {
            chips.push('<span class="g-chip">Перемирие до ' + (G.startYear + C.truceUntil(G, a, b)) + "</span>");
        }
        return chips.join(" ");
    }

    function showFleet(id) {
        const f = fleetById(id);
        if (!f) {
            if (sidePanel === "fleet") {
                closeSide();
            }
            return;
        }
        const own = f.owner === G.player;
        let html = '<div class="g-owner">' + flag(f.owner) + "<span>" + esc(nameOf(f.owner)) + "</span></div>";
        html += row("Военных кораблей", fmt(f.ships));
        html += row(f.path.length ? "Плывёт в" : "Стоит в", esc(G.seas[f.path.length ? f.path[f.path.length - 1] : f.sea].name));
        const cargo = f.cargo || [];
        html += row("Войско на борту", cargo.length ? men(C.cargoUnits(f)) + " (мест ещё на " + men(C.cargoSpace(f)) + ")" : "нет (мест на " + men(C.cargoSpace(f)) + ")");
        if (own) {
            html += '<p class="g-note">Нажмите на флот, потом на море, куда плыть. Флот бьётся с вражескими кораблями и перекрывает их торговлю. На корабль садится ' + men(C.CARGO_PER_SHIP) +
                ": подведите флот к своему берегу, где стоит войско, и в панели войска нажмите «Погрузить на флот».</p>";
            if (cargo.length) {
                html += '<p class="g-note"><b>Десант:</b> выберите флот и нажмите на берег, где высадиться. На чужом берегу будет бой (с флотом рядом — в полную силу).</p>';
            }
        }
        openSide("fleet", own ? "Ваш флот" : "Чужой флот", html, id);
    }

    function renderSea(z) {
        const s = G.seas[z];
        const coast = s.coast.map(function (p) { return G.provinces[p].name; });
        return '<p class="g-note">Море не дорога: войско можно перевезти только с берега на берег, это стоит монет, ' +
            'а высадка слабее обычной атаки.</p>' +
            row("Берега", coast.length ? esc(coast.slice(0, 8).join(", ")) + (coast.length > 8 ? "…" : "") : "нет") + seaFleetsHtml(z);
    }

    function seaFleetsHtml(z) {
        if (!seaVisible(z)) {
            return '<p class="g-note">Море в тумане: чьи здесь корабли, не видно.</p>';
        }
        const here = (G.fleets || []).filter(function (f) { return f.sea === z && !f.path.length; });
        if (!here.length) {
            return row("Флоты", "нет");
        }
        let html = '<div class="g-group">Флоты</div>';
        here.forEach(function (f) {
            html += row(nameOf(f.owner), fmt(f.ships) + " кор.");
        });
        const mine = C.shipsIn(G, G.player, z);
        const foe = C.enemyShipsIn(G, G.player, z);
        if (foe > 0 && foe > mine) {
            html += '<p class="g-warn">Враг держит это море: ваши порты на его берегу не торгуют.</p>';
        }
        return html;
    }

    function resText(p) {
        if (!p.res) {
            return "нет";
        }
        const R = C.RESOURCES[p.res];
        return resIco(p.res) + " " + esc(R.name) + (p.mine ? " · " + esc(R.mine.toLowerCase()) + " работает" : " · не добывается");
    }

    function buildBar(p) {
        if (!p.build) {
            return "";
        }
        const B = C.BUILDS[p.build.t];
        const pct = Math.round((1 - p.build.left / p.build.total) * 100);
        return '<div class="g-group">' + esc(B.name) + ": ещё " + buildText(p.build.left) + "</div>" +
            '<div class="g-bar"><span style="width:' + pct + '%"></span></div>';
    }

    const KIND = { city: "Город", town: "Посёлок", village: "Деревня" };

    function troopsText(mix, units) {
        const parts = [];
        C.TROOP_KEYS.forEach(function (k) {
            const n = Math.round((mix[k] || 0) * units);
            if (n > 0) {
                parts.push(C.TROOPS[k].name.toLowerCase() + " " + fmt(n * C.SOLDIERS));
            }
        });
        return parts.length ? parts.join(", ") : "нет";
    }

    function showProvince(pid) {
        if (!isVisible(pid)) {
            showFoggedProvince(pid);
            return;
        }
        const p = G.provinces[pid];
        const T = C.TERRAIN[p.terrain];
        const owner = p.owner;
        const mine = owner === G.player;
        const S = G.geo.subs;
        const sub = selectedSub >= 0 && S[selectedSub] && S[selectedSub].region === pid ? S[selectedSub] : S[p.city];
        let html = "";
        html += '<div class="g-owner">' + flag(owner) + '<span>' + esc(nameOf(owner)) + "</span>" +
            (owner >= 0 && nation(owner).capital === pid ? '<span class="g-chip">Столица</span>' : "") + "</div>";
        if (sub.kind !== "city") {
            html += '<div class="g-place"><b>' + KIND[sub.kind] + " " + esc(sub.name) + "</b>" +
                (sub.occ >= 0 ? '<span class="g-chip bad">Занята: ' + esc(nameOf(sub.occ)) + "</span>" : "") +
                "<small>Входит в область с городом " + esc(p.name) + ". Область переходит к тому, кто возьмёт город.</small></div>";
        }
        const occ = p.subs.filter(function (sid) { return S[sid].occ >= 0; }).length;
        html += row("Деревни и посёлки", (p.subs.length - 1) + (occ ? " (занято врагом: " + occ + ")" : ""));
        html += row("Рельеф", esc(T.name) + (T.def ? " (защита +" + Math.round(T.def * 100) + "%)" : ""));
        html += row("Население", people(p.pop));
        html += row("Город", p.dev + " из 6");
        html += row("Стены", p.fort ? p.fort + " из 3" : "нет");
        html += row("Фермы", (p.farm || 0) + " из 3");
        html += row("Ресурс", resText(p));
        if (p.coastal) {
            const ports = [];
            if (p.tport) {
                ports.push("торговый (кораблей " + (p.tships || 0) + ")");
            }
            if (p.wport) {
                ports.push("военный");
            }
            html += row("Порт", ports.length ? ports.join(", ") : "нет, берег моря");
            if (p.tport && C.blockaded(G, p)) {
                html += '<p class="g-warn">Море перекрыто вражеским флотом: торговые корабли стоят без дохода.</p>';
            }
        }
        html += row("Стража города", (p.guard || 0) + " из " + C.guardCap(G, p) + " (не уходит в походы)");
        html += row("Прокормит войско", "до " + men(C.supplyCap(p)));
        html += row("Гарнизон", men(p.army));
        if (p.army > 0) {
            html += '<p class="g-note">' + esc(troopsText(p.mix, p.army)) + "</p>";
        }
        html += buildBar(p);

        if (mine) {
            const n = me();
            const busy = Boolean(p.build);
            const dc = C.buildCost(G, G.player, pid, "develop");
            const fc = C.buildCost(G, G.player, pid, "fort");
            const chosen = sel && sel.kind === "garrison" && sel.pid === pid;
            if (chosen) {
                html += '<div class="g-send"><label class="g-range-label" for="sendRange">Отправить в поход: <b id="sendCount">' + sel.count + "</b> тыс. из " + p.army + " тыс. воинов</label>" +
                    '<input class="g-range" type="range" id="sendRange" min="1" max="' + p.army + '" value="' + sel.count + '">' +
                    '<p class="g-note">Нажмите на карту, куда идти. Деревни по пути занимаются сразу, город нужно штурмовать.</p></div>';
            }
            html += '<div class="g-actions">';
            if (!chosen) {
                html += '<button class="g-btn g-primary" data-act="select" data-arg="' + pid + '"' + (p.army > 0 ? "" : " disabled") + ">Выбрать войско для похода</button>";
            }
            html += "</div>";
            const gc = C.guardCap(G, p);
            html += '<div class="g-actions"><button class="g-btn" data-act="guard" data-arg="' + pid + '"' + ((p.guard || 0) < gc && n.gold >= C.GUARD_COST ? "" : " disabled") +
                ">Набрать стражу · " + moneyShort(C.GUARD_COST * Math.max(1, Math.min(2, gc - (p.guard || 0)))) + " · сейчас " + (p.guard || 0) + " из " + gc + "</button></div>";
            html += '<div class="g-group">Нанять войско</div><div class="g-chips">';
            [1, 5, 10, 50, 100].forEach(function (k) {
                html += '<button class="g-chip-btn' + (recruitSize === k ? " active" : "") + '" data-act="rsize" data-arg="' + pid + ":" + k + '">' + men(k).replace(" воинов", "") + "</button>";
            });
            html += '</div><p class="g-note">Новобранцев сейчас: ' + men(Math.floor(n.manpower)) + ". Всего войско может быть до " + men(C.MAX_UNITS) + ".</p>";
            html += '<div class="g-troops">';
            const iron = C.hasRes(G, G.player, "iron");
            C.TROOP_KEYS.forEach(function (k) {
                const T2 = C.TROOPS[k];
                const cost = C.recruitCost(G, G.player, k) * recruitSize;
                const can = n.gold >= C.recruitCost(G, G.player, k) && n.manpower >= 1 && (!T2.iron || iron);
                html += '<button class="g-troop" data-act="recruit" data-arg="' + pid + ":" + k + '"' + (can ? "" : " disabled") + ' title="' + esc(T2.note) + '">' +
                    troopIcon(k) + "<b>" + esc(T2.name) + "</b><small>" + moneyShort(cost) + "</small></button>";
            });
            html += "</div>";
            html += '<div class="g-group">Стройки</div><div class="g-actions">';
            html += '<button class="g-btn" data-act="develop" data-arg="' + pid + '"' + (!busy && p.dev < 6 && n.gold >= dc ? "" : " disabled") + ">Расширить город · " + moneyShort(dc) + " · " + buildText(C.buildDays(G, G.player, "develop")) + "</button>";
            html += '<button class="g-btn" data-act="fortify" data-arg="' + pid + '"' + (!busy && p.fort < 3 && n.gold >= fc ? "" : " disabled") + ">Строить стены · " + moneyShort(fc) + " · " + buildText(C.buildDays(G, G.player, "fort")) + "</button>";
            const ffc = C.buildCost(G, G.player, pid, "farm");

            html += '<button class="g-btn" data-act="farm" data-arg="' + pid + '"' + (!busy && (p.farm || 0) < 3 && n.gold >= ffc ? "" : " disabled") + ">Ферма · " + moneyShort(ffc) + " · " + buildText(C.buildDays(G, G.player, "farm")) + "</button>";
            if (p.res && !p.mine) {
                const mc = C.buildCost(G, G.player, pid, "mine");
                html += '<button class="g-btn" data-act="mine" data-arg="' + pid + '"' + (!busy && n.gold >= mc ? "" : " disabled") + ">" + esc(C.RESOURCES[p.res].mine) + " · " + moneyShort(mc) + " · " + buildText(C.buildDays(G, G.player, "mine")) + "</button>";
            }
            html += "</div>";
            if (p.coastal) {
                const tc = C.buildCost(G, G.player, pid, "tport");
                const wc = C.buildCost(G, G.player, pid, "wport");
                html += '<div class="g-group">Порт и флот</div><div class="g-actions">';
                if (!p.tport) {
                    html += '<button class="g-btn" data-act="tport" data-arg="' + pid + '"' + (!busy && n.gold >= tc ? "" : " disabled") + ">Торговый порт · " + moneyShort(tc) + " · " + buildText(C.buildDays(G, G.player, "tport")) + "</button>";
                } else {
                    html += '<button class="g-btn" data-act="tship" data-arg="' + pid + '"' + ((p.tships || 0) < C.TSHIP_MAX && n.gold >= C.TSHIP_COST ? "" : " disabled") + ">Торговый корабль · " + moneyShort(C.TSHIP_COST) + " · " + (p.tships || 0) + " из " + C.TSHIP_MAX + ", +" + moneyShort(C.TSHIP_INCOME) + " в год</button>";
                }
                if (!p.wport) {
                    html += '<button class="g-btn" data-act="wport" data-arg="' + pid + '"' + (!busy && n.gold >= wc ? "" : " disabled") + ">Военный порт · " + moneyShort(wc) + " · " + buildText(C.buildDays(G, G.player, "wport")) + "</button>";
                } else {
                    html += '<button class="g-btn" data-act="wship" data-arg="' + pid + '"' + (n.gold >= C.wshipCost(G, G.player) ? "" : " disabled") + ">Военный корабль · " + moneyShort(C.wshipCost(G, G.player)) + "</button>";
                }
                html += "</div>";
            }
            html += '<p class="g-note">Большой город даёт больше монет и людей. Стены помогают при обороне. Фермы дают урожай осенью, чтобы народ и войско не голодали. ' +
                (p.res ? "Рудник: " + esc(C.RESOURCES[p.res].note) + ". " : "") + "В области идёт одна стройка за раз.</p>";
        } else if (owner >= 0 && G.player >= 0) {
            html += row("Отношения с вами", relText(C.getRel(G, G.player, owner)));
            const chips = statusChips(G.player, owner);
            if (chips) {
                html += '<div class="g-chips">' + chips + "</div>";
            }
            html += '<div class="g-actions"><button class="g-btn" data-act="nation" data-arg="' + owner + '">Дипломатия: ' + esc(nation(owner).name) + "</button></div>";
        } else if (owner < 0) {
            html += '<p class="g-note">Вольные земли никому не принадлежат. Их можно занять войском без объявления войны, ' +
                "но местные ополченцы будут защищаться.</p>";
        }
        openSide("province", p.name, html, pid);
        keepVisible(pid);
    }

    // Область в тумане: только то, что известно по старым сведениям
    function showFoggedProvince(pid) {
        const p = G.provinces[pid];
        const T = C.TERRAIN[p.terrain];
        const owner = G.known[pid];
        if (owner === UNKNOWN) {
            let html0 = '<div class="g-owner"><span>Неизведанные земли</span><span class="g-chip">В тумане</span></div>';
            html0 += '<p class="g-note">Сюда ещё не доходили ни ваши люди, ни ваши шпионы. Кто здесь правит и что тут происходит, неизвестно. ' +
                "Подведите войско, расширьте границу или зашлите шпионов в соседнюю страну через «Дипломатию».</p>";
            openSide("province", "Неизведанные земли", html0, pid);
            keepVisible(pid);
            return;
        }
        let html = '<div class="g-owner">' + flag(owner) + '<span>' + esc(nameOf(owner)) + '</span><span class="g-chip">В тумане</span></div>';
        html += '<p class="g-note">Эти земли далеко, и что там сейчас, не видно: войска, стройки и захваты скрыты. ' +
            "На карте они показаны по последним сведениям. Чтобы увидеть их, подведите туда войско, расширьте границу или зашлите шпионов.</p>";
        html += row("Рельеф", esc(T.name));
        html += row("Деревни и посёлки", String(p.subs.length - 1));
        html += row("Ресурс", resText(p));
        if (owner >= 0 && owner !== G.player && G.player >= 0 && nation(owner).alive) {
            html += '<div class="g-actions"><button class="g-btn" data-act="nation" data-arg="' + owner + '">Дипломатия: ' + esc(nation(owner).name) + "</button></div>";
        }
        openSide("province", p.name, html, pid);
        keepVisible(pid);
    }

    // Маленький значок рода войск для кнопок
    function troopIcon(k) {
        const icons = {
            sword: '<path d="M5 19 L17 7 M14 6 L18 10 M6 15 L9 18"/>',
            spear: '<path d="M12 22 L12 6 M9 7 L12 2 L15 7 Z"/>',
            bow: '<path d="M7 3 Q19 12 7 21 M7 3 L7 21"/>',
            xbow: '<path d="M4 10 L20 10 M16 5 Q20 10 16 15 M10 10 L10 20"/>',
            horse: '<path d="M5 18 L5 12 Q5 8 10 8 L15 8 L19 4 L20 8 L18 11 L18 18 M9 18 L9 13 M14 18 L14 13"/>'
        };
        return '<svg viewBox="0 0 24 24" aria-hidden="true">' + icons[k] + "</svg>";
    }

    function showArmy(id) {
        const a = armyById(id);
        if (!a) {
            if (sidePanel === "army") {
                closeSide();
            }
            return;
        }
        const own = a.owner === G.player;
        if (!own && !armyVisible(a)) {
            if (sidePanel === "army") {
                closeSide();
            }
            return;
        }
        const S = G.geo.subs;
        const destSub = a.path.length ? S[a.path[a.path.length - 1]] : null;
        const destOwner = destSub ? G.provinces[destSub.region].owner : -1;
        const here = S[a.at];
        const gen0 = C.genOf(G, a);
        const si = C.supplyInfo(G, a);
        const tone = si.sup >= 60 ? "good" : si.sup >= 30 ? "warn" : "bad";
        let html = panelHead(a.owner, nameOf(a.owner), esc(troopsText(a.mix, a.units)));
        html += tiles([
            ["Воинов", menShort(a.units)],
            ["Снабжение", Math.round(si.sup) + "%", tone],
            ["Полководец", gen0 ? "ур. " + gen0.level : "нет"]
        ]);
        html += '<p class="g-note">' + esc(si.why[0].toUpperCase() + si.why.slice(1)) + ". Край прокормит до " + men(si.cap) + ". Снабжение " +
            (si.rate >= 0 ? "+" : "") + si.rate + " в день." +
            (si.sup < 30 ? " Войско голодает: теряет людей и бьётся слабее." : si.rate < 0 ? " Запасы тают: без своих земель рядом войско начнёт голодать." : "") + "</p>";
        if (destSub) {
            html += row("Идёт в", esc(KIND[destSub.kind].toLowerCase() + " " + destSub.name) + (destOwner !== a.owner ? " (" + esc(nameOf(destOwner)) + ")" : ""));
            html += row("Осталось", moveText(C.daysLeft(G, a)));
        } else {
            html += row("Стоит в", esc(KIND[here.kind].toLowerCase() + " " + here.name));
        }
        const gen = C.genOf(G, a);
        html += row("Полководец", gen ? esc(gen.name) + " · уровень " + gen.level + " (+" + Math.round(gen.level * C.GEN_PER_LEVEL * 100) + "%)" : "нет");
        if (own) {
            const free = C.freeGenerals(G, G.player).sort(function (x, y) { return y.level - x.level; });
            html += '<div class="g-actions">';
            free.forEach(function (g) {
                html += '<button class="g-btn" data-act="assignGen" data-arg="' + g.id + ":" + a.id + '">Назначить: ' + esc(g.name) + " · ур. " + g.level + "</button>";
            });
            if (gen) {
                html += '<button class="g-btn" data-act="unassignGen" data-arg="' + a.id + '">Снять полководца</button>';
            }
            html += "</div><div class=\"g-actions\">";
            html += '<button class="g-btn" data-act="split" data-arg="' + a.id + '"' + (a.units >= 2 ? "" : " disabled") + ">Разделить 50 / 50</button>";
            const ships = C.boardable(G, a);
            if (ships.length) {
                html += '<button class="g-btn g-primary" data-act="embark" data-arg="' + a.id + ":" + ships[0].id + '">' + ico("ship") + " Погрузить на флот</button>";
            }
            const hp = G.provinces[S[a.at].region];
            if (!a.path.length && hp.owner === G.player && a.at === hp.city) {
                html += '<button class="g-btn" data-act="disband" data-arg="' + a.id + '">Оставить в городе</button>';
            }
            if (!free.length && !gen) {
                html += '<p class="g-note">Свободных полководцев нет. Нанять можно в «Державе».</p>';
            }
            html += "</div>";
            html += '<p class="g-note">Чтобы повернуть войско, нажмите на другую провинцию. Чужие земли по пути придётся брать с боем.</p>';
            if (nation(G.player).capital >= 0) {
                html += '<div class="g-actions"><button class="g-btn" data-act="home" data-arg="' + id + '">Вернуть в столицу</button></div>';
            }
        } else if (G.player >= 0 && destSub && destOwner === G.player) {
            html += '<p class="g-warn">Это войско идёт на вашу провинцию.</p>';
        }
        openSide("army", own ? "Ваше войско" : "Чужое войско", html, id);
    }

    /* ---------- Дипломатия ---------- */

    // Страна в списке дипломатии: её земли видно, это союзник, враг или там наши шпионы
    function diploVisible(id) {
        return nationKnown(id) || C.atWar(G, G.player, id);
    }

    function renderDiplomacy() {
        const meId = G.player;
        const all = G.nations.filter(function (n) { return n.alive && n.id !== meId; });
        const hidden = all.filter(function (n) { return !diploVisible(n.id); }).length;
        const list = all.filter(function (n) { return diploVisible(n.id); }).map(function (n) {
            const prio = C.atWar(G, meId, n.id) ? 0 : C.allied(G, meId, n.id) ? 1 : C.areNeighbors(G, meId, n.id) ? 2 : 3;
            return { n: n, prio: prio, rel: C.getRel(G, meId, n.id) };
        }).sort(function (a, b) { return a.prio - b.prio || b.rel - a.rel; });
        const groups = ["Война", "Союзники", "Соседи", "Остальные"];
        let html = tiles([
            ["Войны", C.enemiesOf(G, meId).length, C.enemiesOf(G, meId).length ? "bad" : ""],
            ["Союзники", C.alliesOf(G, meId).length, C.alliesOf(G, meId).length ? "good" : ""],
            ["Договоры", C.tradePartners(G, meId).length]
        ]);
        html += '<p class="g-note">Нажмите на страну в списке или прямо на карте: откроется дипломатия с ней.</p>';
        let last = -1;
        list.forEach(function (it) {
            if (it.prio !== last) {
                html += '<div class="g-group">' + groups[it.prio] + "</div>";
                last = it.prio;
            }
            const n = it.n;
            html += '<button class="g-nation-row" data-act="nation" data-arg="' + n.id + '">' + flag(n.id) +
                '<span class="g-nr-name">' + esc(n.name) + '<small>' + (nationKnown(n.id) ? C.ownedBy(G, n.id).length + " пров. · войско " + menShort(C.strength(G, n.id)) : "в тумане") +
                (C.spyLeft(G, n.id) > 0 ? " · шпионы" : "") + "</small></span>" +
                relText(it.rel) + "</button>";
        });
        if (!list.length) {
            html += '<p class="g-note">Рядом пока никого не видно.</p>';
        }
        if (hidden) {
            html += '<p class="g-note">Ещё ' + hidden + " " + plural(hidden, "страна", "страны", "стран") + " далеко, в тумане. Они появятся здесь, когда вы увидите их земли.</p>";
        }
        return html;
    }

    function rulerBlock(id) {
        const n = nation(id);
        const r = n.ruler;
        if (!r) {
            return "";
        }
        const T = C.TRAITS[r.trait];
        const age = G.year - r.born;
        return '<div class="g-ruler"><div class="g-ruler-crest" style="background:' + n.color + '">' + esc(r.name.charAt(0)) + "</div><div>" +
            "<b>" + esc(C.RULER_TITLE[n.gov]) + " " + esc(r.name) + "</b>" +
            "<small>" + age + " " + plural(age, "год", "года", "лет") + ", правит с " + r.since + " года</small>" +
            (T ? '<small class="g-trait">' + esc(T.name) + ": " + esc(T.note) + "</small>" : "") + "</div></div>";
    }

    function economyBlock(id) {
        const eco = C.economy(G, id);
        const m = eco.mines;
        let html = row("Население", people(eco.pop));
        html += row("Доход в год", "+" + money(eco.income));
        html += row("Содержание войска", "−" + money(eco.upkeep));
        html += row("Итого за год", signedMoney(eco.net));
        html += row("Провизия", fmt(nation(id).food) + " (урожай " + fmt(eco.harvest) + ", едят " + fmt(eco.eat) + " в год)");
        const parts = [];
        C.RES_KEYS.forEach(function (k) {
            if (m[k]) {
                parts.push(resIco(k) + " " + C.RESOURCES[k].name.toLowerCase() + (m[k] > 1 ? " " + m[k] : ""));
            }
        });
        html += row("Добыча", parts.length ? parts.join(", ") + " (+" + fmt(eco.mineIncome) + ")" : "нет");
        const ports = C.ownedBy(G, G.player).filter(function (p) { return p.tport; });
        if (ports.length) {
            html += row("Торговля", ports.length + " " + plural(ports.length, "порт", "порта", "портов") + " (+" + fmt(eco.tradeIncome) + ")");
        }
        return html;
    }

    // Шпионы против страны: разведка и диверсии
    function spyHtml(id) {
        const meId = G.player;
        const free = C.agentsOf(G, meId);
        const ch = Math.round(C.spyChance(G, meId, id) * 100);
        const chS = Math.max(25, ch - 15);
        const left = C.spyLeft(G, id);
        let html = row("Свободных шпионов", free + (free ? "" : " — наймите в разделе «Страна»"));
        if (left > 0) {
            html += '<p class="g-note">Наш шпион там ещё ' + left + " мес.: видны их земли, войска, торговые пути, а столица светится на карте.</p>";
        } else {
            html += '<button class="g-btn" data-act="spy" data-arg="' + id + '"' + (free > 0 ? "" : " disabled") + ">" + ico("spy") + " Разведка на год · успех " + ch + "%</button>";
        }
        Object.keys(C.SABOTAGE).forEach(function (k) {
            html += '<button class="g-btn" data-act="sab" data-arg="' + id + ":" + k + '"' + (free > 0 ? "" : " disabled") + ">" + ico("burst") + " " + C.SABOTAGE[k].name + " · " + chS + "%</button>";
        });
        html += '<p class="g-note">Диверсия: ' + Object.keys(C.SABOTAGE).map(function (k) { return C.SABOTAGE[k].name.toLowerCase() + " — " + C.SABOTAGE[k].note; }).join("; ") +
            ". Если шпиона поймают, он пропадёт, а отношения испортятся. После задания шпион возвращается домой.</p>";
        return html;
    }

    function renderNation(id) {
        const n = nation(id);
        const meId = G.player;
        const war = C.atWar(G, meId, id);
        const ally = C.allied(G, meId, id);
        const knownNow = nationKnown(id);
        const spyMonths = C.spyLeft(G, id);
        let html = panelHead(id, n.name, esc(C.GOVS[n.gov].name), relText(C.getRel(G, meId, id)));
        let chips = statusChips(meId, id);
        if (spyMonths > 0) {
            chips += '<span class="g-chip good">Наши шпионы: ещё ' + daysText(spyMonths * 30) + "</span>";
        }
        if (n.crisis > 0) {
            chips += '<span class="g-chip bad">Кризис: ещё ' + daysText(n.crisis * 30) + "</span>";
        }
        if (chips) {
            html += '<div class="g-chips">' + chips + "</div>";
        }
        html += rulerBlock(id);
        const mineStr = C.strength(G, meId);
        const theirStr = knownNow ? C.strength(G, id) : -1;
        html += tiles([
            ["Провинции", knownNow ? C.ownedBy(G, id).length : "?"],
            ["Войско", knownNow ? menShort(theirStr) : "?", knownNow ? (theirStr > mineStr * 1.2 ? "bad" : theirStr < mineStr * 0.8 ? "good" : "") : ""],
            ["Казна", knownNow ? moneyShort(n.gold) : "?"],
            ["Порядок", Math.round(n.stability)],
            ["Ваше войско", menShort(mineStr)],
            ["Отношения", relText(C.getRel(G, meId, id))]
        ]);
        if (!knownNow) {
            html += '<p class="g-note">Страна в тумане: её войско, казну и земли видно, если она рядом, если это ваш союзник или если там ваши шпионы.</p>';
        }
        const theirAllies = C.alliesOf(G, id).map(function (m) { return m.name; });
        const theirWars = C.enemiesOf(G, id).map(function (m) { return m.name; });
        html += card("Связи", row("Союзники", theirAllies.length ? esc(theirAllies.join(", ")) : "нет") +
            row("Воюет с", theirWars.length ? esc(theirWars.join(", ")) : "ни с кем") +
            (war ? row("Ход войны", warText(C.warScore(G, meId, id))) : ""));
        if (knownNow) {
            html += card("Хозяйство", economyBlock(id));
        }

        const tab = war ? "war" : (nationTab[id] || "rel");
        if (war) {
            // Во время войны — только мирные переговоры
            const price = C.peacePrice(G, meId, id);
            const trib = C.tributeOf(G, meId, id);
            html += '<section class="g-card"><div class="g-card-h">Мирные переговоры</div>';
            html += '<p class="g-note">Идёт война. Пока она не кончится, торговать и договариваться о союзе нельзя: только мир.</p>';
            html += '<div class="g-actions">';
            html += '<button class="g-btn g-primary" data-act="peace" data-arg="' + id + '">Предложить мир</button>';
            html += '<button class="g-btn" data-act="peacePay" data-arg="' + id + '"' + (me().gold >= price ? "" : " disabled") + ">Мир за выкуп · " + money(price) + "</button>";
            html += '<button class="g-btn" data-act="tribute" data-arg="' + id + '"' + (trib > 0 ? "" : " disabled") + ">" +
                (trib > 0 ? "Мир с данью: взять " + money(trib) : "Потребовать дань (сначала побеждайте)") + "</button>";
            html += '<button class="g-btn" data-act="showNation" data-arg="' + id + '">Показать на карте</button>';
            html += "</div>";
            html += "</section>";
            html += card("Шпионы на войне", '<div class="g-actions">' + spyHtml(id) + "</div>");
        } else {
            html += '<section class="g-card g-card-tabs">';
            const tabs = [["rel", "Отношения"], ["trade", "Торговля"], ["union", "Союз"], ["spy", "Шпионы"], ["war", "Война"]];
            html += '<div class="g-tabs">' + tabs.map(function (t) {
                return '<button class="g-tab' + (t[0] === tab ? " active" : "") + '" data-act="ntab" data-arg="' + id + ":" + t[0] + '">' + t[1] + "</button>";
            }).join("") + "</div>";
            html += '<div class="g-actions">';
            if (tab === "rel") {
                html += '<button class="g-btn" data-act="gift" data-arg="' + id + '"' + (me().gold >= 25 ? "" : " disabled") + ">Подарок · " + money(25) + " · отношения +</button>";
                html += '<button class="g-btn" data-act="showNation" data-arg="' + id + '">Показать на карте</button>';
            } else if (tab === "spy") {
                html += spyHtml(id);
            } else if (tab === "trade") {
                const val = C.tradeDealValue(G, id);
                if (C.trading(G, meId, id)) {
                    html += '<p class="g-note">Торговый договор действует: вы получаете около ' + moneyShort(C.tradeDealValue(G, id, meId)) + ' в год, они тоже получают выгоду. Война его разрывает.</p>';
                    html += '<button class="g-btn g-danger" data-act="endTrade" data-arg="' + id + '">Разорвать договор (отношения хуже)</button>';
                } else {
                    html += '<p class="g-note">Торговый договор: купцы ходят между странами, обе получают монеты каждый год. Вам он даст около ' + moneyShort(C.tradeDealValue(G, id, meId)) + ' в год. Чем больше их города, тем выгоднее.</p>';
                    html += '<button class="g-btn g-primary" data-act="trade" data-arg="' + id + '">Предложить торговый договор</button>';
                }
                const mineM = C.minesOf(G, meId);
                const theirM = C.minesOf(G, id);
                const gain = C.RES_KEYS.filter(function (k) { return theirM[k] > 0 && !mineM[k]; });
                const give = C.RES_KEYS.filter(function (k) { return mineM[k] > 0 && !theirM[k]; });
                html += row("Получите от них", gain.length ? gain.map(function (k) { return resIco(k) + " " + C.RESOURCES[k].name.toLowerCase(); }).join(", ") : "ничего нового");
                html += row("Им нужно от вас", give.length ? give.map(function (k) { return resIco(k) + " " + C.RESOURCES[k].name.toLowerCase(); }).join(", ") : "ничего");
                if (C.trading(G, meId, id) && C.routeCut(G, meId, id)) {
                    html += '<p class="g-warn">Торговый путь перерезан войной: пока враг стоит на пути, договор ничего не даёт.</p>';
                }
                const partners = C.tradePartners(G, meId).map(function (m) { return m.name; });
                html += row("Ваши договоры", partners.length ? esc(partners.join(", ")) : "нет");
            } else if (tab === "union") {
                if (ally) {
                    html += '<p class="g-note">Вы союзники: защищаете друг друга, по их землям можно проходить.</p>';
                    html += '<button class="g-btn g-danger" data-act="breakAlliance" data-arg="' + id + '">Разорвать союз</button>';
                } else {
                    html += '<p class="g-note">Союзники вступают в войны друг за друга. Пакт о ненападении запрещает нападать 10 лет.</p>';
                    html += '<button class="g-btn g-primary" data-act="alliance" data-arg="' + id + '">Предложить союз</button>';
                    if (C.napUntil(G, meId, id) <= G.turn) {
                        html += '<button class="g-btn" data-act="nap" data-arg="' + id + '">Пакт о ненападении</button>';
                    }
                }
            } else {
                html += row("Их войско", knownNow ? men(C.strength(G, id)) : "неизвестно");
                html += row("Ваше войско", men(C.strength(G, meId)));
                if (ally) {
                    html += '<p class="g-note">С союзником воевать нельзя: сначала разорвите союз.</p>';
                } else {
                    html += '<p class="g-note">Война разорвёт торговлю с ними. Их союзники могут вступить в войну. Война дорого стоит: войско на 30% дороже, народ устаёт, доход и новобранцы убывают, а земли, куда придёт враг, разоряются.</p>';
                    html += '<button class="g-btn g-danger" data-act="war" data-arg="' + id + '">Объявить войну</button>';
                }
            }
            html += "</div></section>";
        }
        html += '<div class="g-answer" id="dipAnswer" hidden></div>';
        html += '<button class="g-btn g-back" data-act="diplomacy">← Все страны</button>';
        return html;
    }

    function warText(score) {
        if (score >= 25) {
            return '<span class="g-odds good">Вы побеждаете</span>';
        }
        if (score >= 5) {
            return '<span class="g-odds ok">Перевес у вас</span>';
        }
        if (score > -5) {
            return '<span class="g-odds warn">Равная</span>';
        }
        if (score > -25) {
            return '<span class="g-odds warn">Перевес у врага</span>';
        }
        return '<span class="g-odds bad">Вы проигрываете</span>';
    }

    function showAnswer(text, good) {
        const box = $("dipAnswer");
        if (box) {
            box.textContent = text;
            box.className = "g-answer " + (good ? "good" : "bad");
            box.hidden = false;
        } else {
            toast(text);
        }
    }

    function confirmWar(id) {
        const check = C.canDeclareWar(G, G.player, id);
        if (!check.ok) {
            toast(check.why);
            return;
        }
        const n = nation(id);
        const theirAllies = C.alliesOf(G, id).filter(function (m) { return !C.allied(G, m.id, G.player); }).map(function (m) { return m.name; });
        let html = "<h3>Объявить войну: " + esc(n.name) + "?</h3>";
        if (theirAllies.length) {
            html += "<p>На их стороне вступят союзники: " + esc(theirAllies.join(", ")) + ".</p>";
        }
        if (check.breaksTreaty) {
            html += '<p class="g-warn">У вас с ними договор. Если его нарушить, порядок в стране упадёт на 15, а все страны станут относиться к вам хуже.</p>';
        }
        html += "<p>Ваши союзники могут прийти на помощь, если хорошо к вам относятся.</p>";
        html += '<div class="g-dialog-buttons"><button class="g-btn" id="wCancel">Отмена</button>' +
            '<button class="g-btn g-danger" id="wGo">Объявить войну</button></div>';
        openDialog(html, false, closeDialog);
        $("wCancel").addEventListener("click", closeDialog);
        $("wGo").addEventListener("click", function () {
            const res = C.declareWar(G, G.player, id);
            closeDialog();
            if (res.ok) {
                toast("Война объявлена" + (res.joined && res.joined.length ? ". Вступили: " + res.joined.join(", ") : "") + ".");
                afterAction();
                showPending();
            }
            openSide("nation", nation(id).name, renderNation(id), id);
        });
    }

    /* ---------- Держава ---------- */

    function agentsHtml() {
        const n = me();
        const free = C.agentsOf(G, G.player);
        const ops = (G.spyOps || []).filter(function (o) { return o.owner === G.player; });
        let html = '<div class="g-group">Шпионы</div>';
        html += row("Свободных", free);
        ops.forEach(function (o) {
            const left = Math.max(0, o.until - (G.year * 12 + G.month));
            html += row(o.kind === "intel" ? "Разведка: " + esc(nation(o.target).name) : "Диверсия: " + esc(nation(o.target).name), "вернётся через " + left + " мес.");
        });
        html += '<p class="g-note">Шпиона посылают из окна страны (раздел «Шпионы»): разведка показывает её земли, войска, торговые пути и столицу, диверсии режут торговлю, жгут стройки и сеют смуту.</p>';
        html += '<div class="g-actions"><button class="g-btn" data-act="hireAgent"' + (n.gold >= C.AGENT_COST ? "" : " disabled") + ">Нанять шпиона · " + moneyShort(C.AGENT_COST) + "</button></div>";
        return html;
    }

    function generalsHtml() {
        const n = me();
        const list = C.generalsOf(G, G.player).sort(function (a, b) { return b.level - a.level; });
        let html = '<div class="g-group">Полководцы</div>';
        if (!list.length) {
            html += '<p class="g-note">Полководцев нет.</p>';
        }
        list.forEach(function (g) {
            const a = g.army ? armyById(g.army) : null;
            html += row(esc(g.name) + " · ур. " + g.level, a ? "ведёт войско (" + men(a.units) + ")" : "в запасе" + (g.wins ? ", побед " + g.wins : ""));
        });
        html += '<p class="g-note">Полководец даёт войску +' + Math.round(C.GEN_PER_LEVEL * 100) + '% силы за уровень (до ' + C.GEN_MAX +
            ' уровня). Бои без случайностей: при равных силах побеждает тот, у кого полководец выше. Уровень растёт за победы. Назначить полководца можно в панели войска в поле.</p>';
        html += '<div class="g-actions">';
        C.GEN_COST.forEach(function (c, lv) {
            html += '<button class="g-btn" data-act="hireGen" data-arg="' + lv + '"' + (n.gold >= c ? "" : " disabled") + ">Нанять полководца ур. " + lv + " · " + moneyShort(c) + "</button>";
        });
        html += "</div>";
        return html;
    }

    function renderRealm() {
        const n = me();
        const rank = C.ranking(G);
        const pos = rank.findIndex(function (r) { return r.id === G.player; }) + 1;
        const years = G.year - G.startYear;
        const ecoR = C.economy(G, G.player);
        let html = panelHead(G.player, n.name, esc(C.GOVS[n.gov].name) + " · " + esc(C.GOVS[n.gov].note) +
            (n.capital >= 0 ? "<br>Столица: " + esc(G.provinces[n.capital].name) : ""));
        html += rulerBlock(G.player);
        html += tiles([
            ["Области", C.ownedBy(G, G.player).length],
            ["Казна", moneyShort(n.gold)],
            ["За год", (ecoR.net >= 0 ? "+" : "") + moneyShort(ecoR.net), ecoR.net >= 0 ? "good" : "bad"],
            ["Порядок", Math.round(n.stability), n.stability < 25 ? "bad" : n.stability < 45 ? "warn" : ""],
            ["Сила войска", "+" + Math.round((C.armyBonus(G, G.player) - 1) * 100) + "%"],
            ["Место в мире", pos + " из " + rank.length]
        ]);
        let warns = "";
        if (n.crisis > 0) {
            warns += '<p class="g-warn">Кризис: доход меньше на четверть, наём дороже. Ещё ' + daysText(n.crisis * 30) + ".</p>";
        }
        if (G.worldCrisis > 0) {
            warns += '<p class="g-warn">В мире кризис из-за множества войн.</p>';
        }
        html += warns;
        html += card("Хозяйство", economyBlock(G.player) +
            row("Размер городов", ecoR.dev) +
            row("Богатство казны", "войско +" + Math.round(C.wealthOf(G, G.player) * 5) + "%, стройки +" + Math.round(C.wealthOf(G, G.player) * 12) + "%") +
            row("Очки", C.score(G, G.player)));

        html += card("Порядок: " + Math.round(n.stability) + " из 100", '<div class="g-bar"><span style="width:' + Math.round(n.stability) + '%"></span></div>' +
            '<p class="g-note">Войны и слишком большая держава снижают порядок, мирные годы повышают. ' +
            "При порядке ниже 25 провинции могут восстать и отделиться. От порядка зависит и доход.</p>");

        html += '<section class="g-card"><div class="g-card-h">Курс страны</div>';
        html += '<div class="g-focus">';
        Object.keys(C.FOCUS).forEach(function (f) {
            const F = C.FOCUS[f];
            html += '<button class="g-focus-btn' + (n.focus === f ? " active" : "") + '" data-act="focus" data-arg="' + f + '"><b>' +
                esc(F.name) + "</b><small>" + esc(F.note) + "</small></button>";
        });
        html += "</div>";
        html += '<p class="g-note">Курс можно менять раз в 5 лет.</p></section>';

        if (!G.sandbox) {
            html += card("Столетие: прошло " + years + " лет из 100", '<div class="g-bar"><span style="width:' + Math.min(100, years) + '%"></span></div>' +
                '<p class="g-note">Через сто лет подводятся итоги по очкам за земли, города, войско и казну. ' +
                "Держава, у которой 60% всех земель, побеждает раньше.</p>");
        } else {
            html += '<p class="g-note">Песочница: без конца игры и без победы. Стройте и воюйте сколько хотите.</p>';
        }
        html += moodHtml();
        html += agentsHtml();
        html += generalsHtml();
        return html;
    }

    /* ---------- Летопись ---------- */

    let chronicleMine = false;

    // Раздел «Армия»: все войска в поле и в городах, разделить и объединить
    function supBar(sup) {
        const c = sup >= 60 ? "#5bc06b" : sup >= 30 ? "#e6c040" : "#e05545";
        return '<span class="g-sup"><span style="width:' + Math.round(sup) + "%;background:" + c + '"></span></span>';
    }

    function renderArmyPanel() {
        const S = G.geo.subs;
        const field = G.armies.filter(function (a) { return a.owner === G.player; }).sort(function (a, b) { return b.units - a.units; });
        const towns = C.ownedBy(G, G.player).filter(function (p) { return p.army > 0; }).sort(function (a, b) { return b.army - a.army; });
        const groupIds = sel && sel.kind === "group" ? sel.armies : sel && sel.kind === "army" ? [sel.id] : [];
        const inField = field.reduce(function (t, a) { return t + a.units; }, 0);
        const inTowns = towns.reduce(function (t, p) { return t + p.army; }, 0);
        let html = tiles([
            ["В поле · " + field.length + " арм.", menShort(inField)],
            ["В городах", menShort(inTowns)],
            ["Полководцы", C.generalsOf(G, G.player).length + " / своб. " + C.freeGenerals(G, G.player).length]
        ]);
        html += '<div class="g-actions">';
        html += '<button class="g-btn" data-act="selAll"' + (field.length ? "" : " disabled") + ">Выбрать все армии</button>";
        html += '<button class="g-btn g-primary" data-act="mergeAll"' + (field.length >= 2 ? "" : " disabled") + ">" +
            (groupIds.length >= 2 ? "Объединить выбранные (" + groupIds.length + ")" : "Объединить все армии в одну") + "</button>";
        html += "</div>";
        html += '<section class="g-card"><div class="g-card-h">В поле</div>';
        if (!field.length) {
            html += '<p class="g-note">Войск в поле нет. Выведите их из города ниже.</p>';
        }
        field.forEach(function (a) {
            const g = C.genOf(G, a);
            const sup = a.sup === undefined ? 100 : a.sup;
            const where = a.path.length ? "идёт в " + (S[a.path[a.path.length - 1]].name || G.provinces[S[a.path[a.path.length - 1]].region].name) + ", " + moveText(C.daysLeft(G, a)) :
                "стоит: " + (S[a.at].name || G.provinces[S[a.at].region].name);
            const picked = groupIds.indexOf(a.id) >= 0;
            html += '<div class="g-army-row"><div class="g-army-title">' + (picked ? ico("check", "ok") + " " : "") + troopIcon(C.mainTroop(a.mix)) + " " + men(a.units) +
                (g ? ' <span class="g-chip">' + ico("star") + " " + esc(g.name) + " ур. " + g.level + "</span>" : "") + " " + supBar(sup) + "</div>" +
                '<div class="g-army-sub">' + esc(where) + "</div>" +
                '<div class="g-actions">' +
                '<button class="g-btn g-small" data-act="armyPick" data-arg="' + a.id + '">' + (picked ? "Убрать из выбора" : "Выбрать") + "</button>" +
                '<button class="g-btn g-small" data-act="armyGo" data-arg="' + a.id + '">Показать</button>' +
                '<button class="g-btn g-small" data-act="split" data-arg="' + a.id + '"' + (a.units >= 2 ? "" : " disabled") + ">50 / 50</button>" +
                "</div></div>";
        });
        html += "</section>";
        html += '<section class="g-card"><div class="g-card-h">В городах</div>';
        towns.forEach(function (p) {
            html += '<div class="g-army-row"><div class="g-army-title">' + ico("fort") + " " + esc(p.name) + ": " + men(p.army) + "</div>" +
                '<div class="g-army-sub">Стража ' + (p.guard || 0) + " из " + C.guardCap(G, p) + " остаётся в городе</div>" +
                '<div class="g-actions">' +
                '<button class="g-btn g-small g-primary" data-act="muster" data-arg="' + p.id + '">Вывести всех в поле</button>' +
                '<button class="g-btn g-small" data-act="musterHalf" data-arg="' + p.id + '"' + (p.army >= 2 ? "" : " disabled") + ">Вывести половину</button>" +
                "</div></div>";
        });
        html += "</section>";
        html += '<p class="g-note">Войска в поле ходят по карте, их можно перетаскивать. Войска в городах выводятся в поле целиком или половиной, стража остаётся. Полководцев нанимают в разделе «Страна», назначают в панели войска.</p>';
        return html;
    }

    // Раздел «Экономика»
    function resourcesHtml() {
        const acc = C.resAccess(G, G.player);
        let html = '<div class="g-group">Ресурсы</div>';
        const line = function (k, how) {
            const R = C.RESOURCES[k];
            return '<div class="g-row"><span>' + resIco(k) + " " + esc(R.name) + "</span><b>" + how + "</b></div>";
        };
        let any = false;
        C.RES_KEYS.forEach(function (k) {
            if (acc.own[k]) {
                html += line(k, "добываем" + (acc.own[k] > 1 ? " ×" + acc.own[k] : ""));
                any = true;
            } else if (acc.imported[k] !== undefined) {
                html += line(k, "по торговле: " + esc(nation(acc.imported[k]).name));
                any = true;
            }
        });
        if (!any) {
            html += '<p class="g-note">Ресурсов пока нет.</p>';
        }
        const miss = C.RES_KEYS.filter(function (k) { return C.RESOURCES[k].kind === "strategic" && !acc.has[k]; });
        if (miss.length) {
            html += '<p class="g-warn">Не хватает: ' + miss.map(function (k) { return C.RESOURCES[k].name.toLowerCase() + " (" + C.RESOURCES[k].note + ")"; }).join("; ") +
                ". Добудьте сами, захватите область с ним или заключите торговый договор со страной, где его добывают.</p>";
        }
        return html;
    }

    function moodHtml() {
        const n = me();
        const mood = Math.round(n.mood === undefined ? 20 : n.mood);
        const mt = C.moodTarget(G, G.player);
        const tone = mood >= 30 ? "good" : mood >= -20 ? "ok" : mood > -60 ? "warn" : "bad";
        let html = '<div class="g-group">Довольство народа</div>';
        html += row("Сейчас", '<span class="g-rel ' + tone + '">' + (mood > 0 ? "+" : "") + mood + "</span> → стремится к " + Math.round(mt.target));
        mt.parts.forEach(function (pt) {
            html += row(pt[0], (pt[1] > 0 ? "+" : "") + pt[1]);
        });
        const w = Math.round(n.weary || 0);
        html += '<div class="g-group">Усталость от войны</div>';
        html += row("Сейчас", '<span class="g-rel ' + (w < 20 ? "good" : w < 40 ? "ok" : w < 70 ? "warn" : "bad") + '">' + w + "%</span>");
        html += '<div class="g-sup"><i style="width:' + w + '%;background:' + (w < 40 ? "#e8c34a" : "#e05a4a") + '"></i></div>';
        if (w > 0) {
            html += row("Доход", "−" + Math.round(w * 0.4) + "%");
            html += row("Новобранцы", "−" + Math.round(w * 0.5) + "%");
        }
        html += '<p class="g-note">Каждый месяц войны народ устаёт, особенно после проигранных битв и когда враг стоит на вашей земле: деревни грабят, люди гибнут и бегут, края беднеют. На войне войско стоит на 30% дороже. От 85% воины начинают дезертировать. В мирное время усталость проходит.</p>';
        html += '<p class="g-note">Довольный народ (выше +50) приносит больше монет. Ниже −50 доход падает и порядок слабеет. Если настроение дойдёт до −100, начнётся гражданская война: около 40% страны и войска перейдут к мятежникам.</p>';
        return html;
    }

    function renderEconomy() {
        const n = me();
        const eco = C.economy(G, G.player);
        let html = row("Казна", money(n.gold));
        html += economyBlock(G.player);
        html += resourcesHtml();
        html += moodHtml();
        const deals = C.tradePartners(G, G.player);
        html += row("Торговые договоры", deals.length ? esc(deals.map(function (m) { return m.name; }).join(", ")) : "нет");
        html += '<div class="g-group">Области</div>';
        C.ownedBy(G, G.player).sort(function (a, b) { return b.dev - a.dev; }).forEach(function (p) {
            const bits = ["город " + p.dev];
            if (p.mine) {
                bits.push("рудник");
            }
            if (p.tport) {
                bits.push("порт, кораблей " + (p.tships || 0));
            }
            if (p.farm) {
                bits.push("ферм " + p.farm);
            }
            html += '<button class="g-nation-row" data-act="goProv" data-arg="' + p.id + '"><span class="g-nr-name">' + esc(p.name) +
                "<small>" + esc(bits.join(" · ")) + " · " + people(p.pop) + "</small></span></button>";
        });
        html += '<p class="g-note">Доход растёт от больших городов, рудников, торговых кораблей и договоров. Курс страны можно сменить в разделе «Страна».</p>';
        return html;
    }

    // Раздел «Стройки»: мир темнеет, светятся свои постройки
    function renderBuildPanel() {
        const own = C.ownedBy(G, G.player);
        const busy = own.filter(function (p) { return p.build; });
        let html = '<p class="g-note">Мир погрузился во тьму: светятся только ваши города и постройки. Нажмите на свою область на карте или в списке, чтобы строить. Значки: ' + ico("city") + " город, " + ico("fort") + " стены, " + ico("farm") + " фермы, " + ico("mine") + " рудник, " + ico("anchor") + " торговый порт, " + ico("swords") + " военный порт.</p>";
        html += row("Идёт строек", busy.length + " из " + own.length + " областей");
        if (busy.length) {
            html += '<div class="g-group">Сейчас строится</div>';
            busy.forEach(function (p) {
                const pct = Math.round((1 - p.build.left / p.build.total) * 100);
                html += '<button class="g-nation-row" data-act="goProv" data-arg="' + p.id + '"><span class="g-nr-name">' + esc(p.name) +
                    "<small>" + esc(C.BUILDS[p.build.t].name) + " · " + pct + "% · ещё " + buildText(p.build.left) + "</small></span></button>";
            });
        }
        html += '<div class="g-group">Можно строить</div>';
        own.filter(function (p) { return !p.build; }).sort(function (a, b) { return b.dev - a.dev; }).forEach(function (p) {
            const have = [ico("city") + p.dev];
            if (p.fort) {
                have.push(ico("fort") + p.fort);
            }
            if (p.farm) {
                have.push(ico("farm") + p.farm);
            }
            if (p.mine) {
                have.push(ico("mine"));
            }
            if (p.tport) {
                have.push(ico("anchor"));
            }
            if (p.wport) {
                have.push(ico("swords"));
            }
            html += '<button class="g-nation-row" data-act="goProv" data-arg="' + p.id + '"><span class="g-nr-name">' + esc(p.name) +
                "<small>" + have.join(" ") + (p.res && !p.mine ? " · есть " + esc(C.RESOURCES[p.res].name.toLowerCase()) : "") + (p.coastal && !p.tport && !p.wport ? " · берег" : "") + "</small></span></button>";
        });
        return html;
    }

    // Новости: разделы, значки, дата; непрочитанные считаются на кнопке «Новости»
    const NEWS_TABS = [
        ["all", "Все"],
        ["mine", "Моя страна"],
        ["war", "Войны"],
        ["ruler", "Правители"],
        ["culture", "Культура"],
        ["disaster", "Беды"],
        ["economy", "Богатство"]
    ];
    const NEWS_KIND = {
        war: ["war", "swords"], expand: ["war", "flag"], bad: ["disaster", "warn"], disaster: ["disaster", "fire"],
        ruler: ["ruler", "crown"], culture: ["culture", "lyre"], economy: ["economy", "coins"],
        peace: ["dip", "branch"], dip: ["dip", "letter"], info: ["dip", "dot"]
    };
    const MONTHS_GEN = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа", "сентября", "октября", "ноября", "декабря"];
    let newsTab = "all";
    let newsSeen = 0;

    function newsGroup(l) {
        return (NEWS_KIND[l.kind] || NEWS_KIND.info)[0];
    }

    function unreadNews() {
        if (!G || !G.log) {
            return 0;
        }
        const total = G.logTotal || G.log.length;
        return Math.max(0, total - newsSeen);
    }

    function updateNewsBadge() {
        const b = document.querySelector('[data-panel="chronicle"]');
        if (!b) {
            return;
        }
        let badge = b.querySelector(".g-badge");
        const k = sidePanel === "chronicle" ? 0 : unreadNews();
        if (!badge) {
            badge = document.createElement("span");
            badge.className = "g-badge";
            b.appendChild(badge);
        }
        badge.hidden = !k;
        badge.textContent = k > 99 ? "99+" : String(k);
    }

    function renderChronicle() {
        newsSeen = G.logTotal || G.log.length;
        setTimeout(updateNewsBadge, 0);
        const list = G.log.filter(function (l) {
            if (newsTab === "mine" || chronicleMine) {
                return (l.about || []).indexOf(G.player) >= 0;
            }
            if (newsTab === "all") {
                return true;
            }
            return newsGroup(l) === newsTab;
        }).slice(-150).reverse();
        let html = '<div class="g-chips g-news-tabs">';
        NEWS_TABS.forEach(function (t) {
            html += '<button class="g-chip-btn' + (newsTab === t[0] ? " active" : "") + '" data-news="' + t[0] + '">' + t[1] + "</button>";
        });
        html += "</div>";
        if (!list.length) {
            html += '<p class="g-note">Пока ничего не произошло.</p>';
        }
        list.forEach(function (l) {
            const k = NEWS_KIND[l.kind] || NEWS_KIND.info;
            const mine = (l.about || []).indexOf(G.player) >= 0;
            const date = (l.month !== undefined ? MONTHS_GEN[l.month] + " " : "") + l.year;
            html += '<div class="g-log ' + esc(l.kind) + (mine ? " mine" : "") + '"><span class="g-news-ico">' + ico(k[1]) + "</span><div><small>" + date + "</small>" + esc(l.text) + "</div></div>";
        });
        return html;
    }

    els.sideBody.addEventListener("click", function (e) {
        const t = e.target.closest("[data-news]");
        if (t) {
            newsTab = t.getAttribute("data-news");
            chronicleMine = false;
            openSide("chronicle", "Новости мира", renderChronicle());
        }
    });

    // Раз в игровой месяц обновляем открытую панель
    els.side.addEventListener("pointerdown", function () {
        sidePressed = true;
    });
    window.addEventListener("pointerup", function () {
        setTimeout(function () {
            sidePressed = false;
        }, 0);
    });

    function refreshSide(force) {
        if (!sidePanel || mode !== "play" || (sidePressed && !force)) {
            return;
        }
        const active = document.activeElement;
        if (active && active.closest && active.closest("#sideBody") && active.tagName === "INPUT") {
            return;
        }
        const answer = $("dipAnswer");
        const answerText = answer && !answer.hidden ? [answer.textContent, answer.className] : null;
        if (sidePanel === "province") {
            const scroll = els.sideBody.scrollTop;
            showProvinceQuiet(sideArg);
            els.sideBody.scrollTop = scroll;
        } else if (sidePanel === "army") {
            showArmy(sideArg);
        } else if (sidePanel === "fleet") {
            showFleet(sideArg);
        } else if (sidePanel === "army-list") {
            const sc = els.sideBody.scrollTop;
            openSide("army-list", "Армия", renderArmyPanel());
            els.sideBody.scrollTop = sc;
        } else if (sidePanel === "economy") {
            openSide("economy", "Экономика", renderEconomy());
        } else if (sidePanel === "build") {
            const sc = els.sideBody.scrollTop;
            openSide("build", "Стройки", renderBuildPanel());
            els.sideBody.scrollTop = sc;
        } else if (sidePanel === "group") {
            if (sel && sel.kind === "group") {
                showGroup();
            } else {
                closeSide();
            }
        } else if (sidePanel === "nation") {
            if (!nation(sideArg).alive) {
                openSide("diplomacy", "Дипломатия", renderDiplomacy());
            } else {
                openSide("nation", nation(sideArg).name, renderNation(sideArg), sideArg);
            }
        } else if (sidePanel === "diplomacy") {
            openSide("diplomacy", "Дипломатия", renderDiplomacy());
        } else if (sidePanel === "realm") {
            openSide("realm", "Ваша страна", renderRealm());
        } else if (sidePanel === "chronicle") {
            openSide("chronicle", "Новости мира", renderChronicle());
        }
        if (answerText && $("dipAnswer")) {
            $("dipAnswer").textContent = answerText[0];
            $("dipAnswer").className = answerText[1];
            $("dipAnswer").hidden = false;
        }
    }

    // Обновить провинцию без сдвига карты
    function showProvinceQuiet(pid) {
        const keep = { s: view.s, tx: view.tx, ty: view.ty };
        showProvince(pid);
        view.s = keep.s;
        view.tx = keep.tx;
        view.ty = keep.ty;
    }

    /* ---------- Обработка кнопок в панели ---------- */

    function buildToast(res, what) {
        toast(res.ok ? what + ": готово через " + buildText(res.days) + "." : res.why);
    }

    function handleAction(act, arg) {
        const id = Number(arg);
        let res;
        switch (act) {
            case "select":
                selectGarrison(id);
                return;
            case "merge":
                mergeSelected();
                return;
            case "unselect":
                clearSel();
                paintHighlight();
                closeSide();
                return;
            case "home": {
                const cap = me().capital;
                sel = { kind: "army", id: id };
                if (cap >= 0) {
                    orderTo(G.provinces[cap].city);
                }
                return;
            }
            case "recruit": {
                const parts = String(arg).split(":");
                const rp = Number(parts[0]);
                res = C.recruit(G, G.player, rp, recruitSize, parts[1]);
                toast(res.ok ? "Нанято: " + C.TROOPS[res.type].name.toLowerCase() + ", " + men(res.count) + "." : res.why);
                afterAction();
                showProvince(rp);
                return;
            }
            case "rsize": {
                const parts = String(arg).split(":");
                recruitSize = Number(parts[1]);
                showProvince(Number(parts[0]));
                return;
            }
            case "muster":
            case "musterHalf": {
                const pm = G.provinces[id];
                res = C.musterArmy(G, G.player, id, act === "musterHalf" ? Math.floor(pm.army / 2) : pm.army);
                if (!res.ok) {
                    toast(res.why);
                    return;
                }
                toast("Войско вышло в поле: " + men(res.army.units) + ". Нажмите на карту, куда идти.");
                selectArmy(res.army.id);
                updateHud();
                draw();
                save();
                return;
            }
            case "split": {
                res = C.splitArmy(G, G.player, id);
                if (!res.ok) {
                    toast(res.why);
                    return;
                }
                toast("Войско разделено: " + men(armyById(id).units) + " и " + men(res.army.units) + ".");
                if (sidePanel === "army-list") {
                    openSide("army-list", "Армия", renderArmyPanel());
                } else {
                    setGroup([id, res.army.id], []);
                }
                draw();
                save();
                return;
            }
            case "disband": {
                res = C.disbandArmy(G, G.player, id);
                if (!res.ok) {
                    toast(res.why);
                    return;
                }
                clearSel();
                toast("Войско осталось в городе.");
                showProvince(res.pid);
                draw();
                save();
                return;
            }
            case "armyPick": {
                const ids = selArmyIds().slice();
                const i = ids.indexOf(id);
                if (i >= 0) {
                    ids.splice(i, 1);
                } else {
                    ids.push(id);
                }
                if (ids.length === 1) {
                    sel = { kind: "army", id: ids[0] };
                    showMoveHint();
                } else if (ids.length > 1) {
                    sel = { kind: "group", armies: ids, pids: [] };
                    showMoveHint();
                } else {
                    clearSel();
                }
                paintHighlight();
                draw();
                openSide("army-list", "Армия", renderArmyPanel());
                return;
            }
            case "armyGo": {
                const a = armyById(id);
                if (a) {
                    const pos = armyPos(a);
                    const rect = els.mapWrap.getBoundingClientRect();
                    view.s = Math.max(view.s, 2.4);
                    view.tx = rect.width / 2 - pos[0] * view.s;
                    view.ty = rect.height / 2 - pos[1] * view.s;
                    clampView();
                    draw();
                }
                return;
            }
            case "selAll":
                selectAllArmies();
                openSide("army-list", "Армия", renderArmyPanel());
                return;
            case "mergeAll": {
                const ids = selArmyIds().length >= 2 ? selArmyIds().slice() : G.armies.filter(function (a) { return a.owner === G.player; }).map(function (a) { return a.id; });
                sel = { kind: "group", armies: ids, pids: [] };
                mergeSelected();
                openSide("army-list", "Армия", renderArmyPanel());
                return;
            }
            case "goProv":
                selected = id;
                paintHighlight();
                centerOn(id, true);
                showProvince(id);
                return;
            case "ntab": {
                const parts = String(arg).split(":");
                nationTab[Number(parts[0])] = parts[1];
                openSide("nation", nation(Number(parts[0])).name, renderNation(Number(parts[0])), Number(parts[0]));
                return;
            }
            case "trade": {
                const ans = C.aiTradeAnswer(G, id, G.player);
                if (ans.yes) {
                    C.makeTrade(G, G.player, id);
                }
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(ans.yes ? "Торговый договор заключён. " + ans.why : ans.why, ans.yes);
                afterAction();
                return;
            }
            case "endTrade":
                res = C.endTrade(G, G.player, id);
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(res.ok ? "Договор разорван." : res.why, res.ok);
                afterAction();
                return;
            case "peacePay":
                res = C.peaceWithPayment(G, G.player, id);
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(res.ok ? "Мир заключён за " + money(res.price) + "." : res.why, res.ok);
                afterAction();
                return;
            case "tribute":
                res = C.demandTribute(G, G.player, id);
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(res.ok ? "Они платят дань " + money(res.amount) + " и просят мира. Мир заключён." : res.why, res.ok);
                afterAction();
                return;
            case "hireGen":
                res = C.hireGeneral(G, G.player, id);
                toast(res.ok ? "Нанят полководец " + res.general.name + ", уровень " + res.general.level + "." : res.why);
                afterAction();
                openSide("realm", "Ваша страна", renderRealm());
                return;
            case "assignGen": {
                const parts = String(arg).split(":");
                res = C.assignGeneral(G, G.player, Number(parts[0]), Number(parts[1]));
                if (!res.ok) {
                    toast(res.why);
                }
                showArmy(Number(parts[1]));
                draw();
                save();
                return;
            }
            case "unassignGen": {
                const a = armyById(id);
                if (a) {
                    C.unassignGeneral(G, a);
                }
                showArmy(id);
                draw();
                save();
                return;
            }
            case "guard":
                res = C.hireGuard(G, G.player, id);
                toast(res.ok ? "Стража выросла на " + res.count + "." : res.why);
                afterAction();
                showProvince(id);
                return;
            case "tport":
                buildToast(C.startBuild(G, G.player, id, "tport"), "Торговый порт строится");
                afterAction();
                showProvince(id);
                return;
            case "wport":
                buildToast(C.startBuild(G, G.player, id, "wport"), "Военный порт строится");
                afterAction();
                showProvince(id);
                return;
            case "tship":
                res = C.buyTradeShip(G, G.player, id);
                toast(res.ok ? "Торговый корабль спущен на воду." : res.why);
                afterAction();
                showProvince(id);
                return;
            case "wship":
                res = C.buildWarships(G, G.player, id, 1);
                toast(res.ok ? "Военный корабль вышел в " + G.seas[res.fleet.sea].name + ". Кораблей во флоте: " + res.fleet.ships + "." : res.why);
                afterAction();
                showProvince(id);
                draw();
                return;
            case "farm":
                buildToast(C.startBuild(G, G.player, id, "farm"), "Ферма строится");
                afterAction();
                showProvince(id);
                return;
            case "develop":
                buildToast(C.startBuild(G, G.player, id, "develop"), "Город растёт");
                afterAction();
                showProvince(id);
                return;
            case "fortify":
                buildToast(C.startBuild(G, G.player, id, "fort"), "Стены строятся");
                afterAction();
                showProvince(id);
                return;
            case "mine":
                buildToast(C.startBuild(G, G.player, id, "mine"), "Рудник строится");
                afterAction();
                showProvince(id);
                return;
            case "nation":
                clearSel();
                openSide("nation", nation(id).name, renderNation(id), id);
                if (nation(id).capital >= 0) {
                    keepVisible(nation(id).capital);
                }
                return;
            case "showNation": {
                const own = C.ownedBy(G, id);
                if (own.length) {
                    centerOn(nation(id).capital >= 0 ? nation(id).capital : own[0].id, true);
                }
                return;
            }
            case "diplomacy":
                openSide("diplomacy", "Дипломатия", renderDiplomacy());
                return;
            case "spy":
                res = C.spy(G, G.player, id);
                refreshFog();
                if (G.mapDirty || (G.dirtyRegions && G.dirtyRegions.size)) {
                    paintDirty();
                }
                openSide("nation", nation(id).name, renderNation(id), id);
                if (!res.ok) {
                    showAnswer(res.why, false);
                } else if (res.caught) {
                    showAnswer("Шпиона поймали. Он пропал, отношения упали до " + res.rel + ".", false);
                } else {
                    showAnswer("Шпион на месте. Целый год видны их земли, войска, торговые пути и столица.", true);
                }
                afterAction();
                return;
            case "sab": {
                const parts = String(arg).split(":");
                const tid = Number(parts[0]);
                res = C.sabotage(G, G.player, tid, parts[1]);
                openSide("nation", nation(tid).name, renderNation(tid), tid);
                if (!res.ok) {
                    showAnswer(res.why, false);
                } else if (res.caught) {
                    showAnswer("Шпиона поймали. Он пропал, отношения упали до " + res.rel + ".", false);
                } else {
                    sfx("alert");
                    showAnswer("Диверсия удалась! " + res.text + " Шпион вернётся через 2 месяца.", true);
                }
                afterAction();
                return;
            }
            case "hireAgent":
                res = C.hireAgent(G, G.player);
                toast(res.ok ? "Нанят шпион. Свободных шпионов: " + res.agents + "." : res.why);
                afterAction();
                openSide("realm", "Ваша страна", renderRealm());
                return;
            case "embark": {
                const parts = String(arg).split(":");
                res = C.embark(G, G.player, Number(parts[0]), Number(parts[1]));
                if (!res.ok) {
                    toast(res.why);
                    return;
                }
                clearSel();
                toast("Войско на кораблях. Выберите флот, плывите и нажмите на берег, где высадиться.");
                showFleet(Number(parts[1]));
                draw();
                save();
                return;
            }
            case "gift":
                res = C.gift(G, G.player, id);
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(res.ok ? "Подарок принят. Отношения теперь " + res.rel + "." : res.why, res.ok);
                afterAction();
                return;
            case "alliance": {
                const ans = C.aiAllianceAnswer(G, id, G.player);
                if (ans.yes) {
                    C.makeAlliance(G, G.player, id);
                }
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(ans.why, ans.yes);
                afterAction();
                return;
            }
            case "nap": {
                const ans = C.aiNapAnswer(G, id, G.player);
                if (ans.yes) {
                    C.makeNap(G, G.player, id);
                }
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(ans.why, ans.yes);
                afterAction();
                return;
            }
            case "peace": {
                const ans = C.aiPeaceAnswer(G, id, G.player);
                if (ans.yes) {
                    C.makePeace(G, G.player, id);
                }
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(ans.yes ? "Мир заключён. " + ans.why : ans.why, ans.yes);
                afterAction();
                return;
            }
            case "war":
                confirmWar(id);
                return;
            case "breakAlliance":
                res = C.breakAlliance(G, G.player, id);
                openSide("nation", nation(id).name, renderNation(id), id);
                showAnswer(res.ok ? "Союз разорван." : res.why, res.ok);
                afterAction();
                return;
            case "focus":
                res = C.setFocus(G, G.player, arg);
                if (!res.ok) {
                    toast(res.why);
                }
                openSide("realm", "Ваша страна", renderRealm());
                afterAction();
                return;
            default:
        }
    }

    function afterAction() {
        refreshFog();
        if (G.mapDirty || (G.dirtySubs && G.dirtySubs.size) || (G.dirtyRegions && G.dirtyRegions.size)) {
            paintDirty();
        }
        updateHud();
        save();
        draw();
        if (G.ended) {
            showEnd();
        }
    }

    document.querySelectorAll("[data-panel]").forEach(function (b) {
        b.addEventListener("click", function () {
            const kind = b.getAttribute("data-panel");
            if (sidePanel === kind || (kind === "army" && sidePanel === "army-list") || (kind === "build" && buildView)) {
                closeSide();
                return;
            }
            clearSel();
            selected = -1;
            paintHighlight();
            openPanel(kind);
        });
    });

    function openPanel(kind) {
        if (kind === "diplomacy") {
            openSide("diplomacy", "Дипломатия", renderDiplomacy());
        } else if (kind === "realm") {
            openSide("realm", "Ваша страна", renderRealm());
        } else if (kind === "army") {
            openSide("army-list", "Армия", renderArmyPanel());
        } else if (kind === "economy") {
            openSide("economy", "Экономика", renderEconomy());
        } else if (kind === "build") {
            openSide("build", "Стройки", renderBuildPanel());
        } else {
            openSide("chronicle", "Новости мира", renderChronicle());
        }
    }

    els.sideBody.addEventListener("change", function (e) {
        if (e.target.id === "chronMine") {
            chronicleMine = e.target.checked;
            openSide("chronicle", "Новости мира", renderChronicle());
        }
        return;
    });

    /* =====================================================
       ВЕРХНЯЯ ПАНЕЛЬ И ВРЕМЯ
       ===================================================== */

    function updateHud() {
        if (mode !== "play") {
            els.hud.hidden = true;
            return;
        }
        const n = me();
        const eco = C.economy(G, G.player);
        els.hud.hidden = false;
        els.hudFlag.style.background = n.color;
        if ($("hudMood")) {
            const md = Math.round(n.mood === undefined ? 20 : n.mood);
            $("hudMood").textContent = (md > 0 ? "+" : "") + md;
            $("hudMood").className = md >= 30 ? "pos" : md <= -50 ? "neg" : "";
        }
        if ($("navFlag")) {
            $("navFlag").style.background = n.color;
        }
        els.hudName.textContent = n.name;
        els.hudYear.textContent = dateText();
        els.hudGold.innerHTML = moneyShort(n.gold) + ' <small class="' + (eco.net >= 0 ? "pos" : "neg") + '">' + signedMoney(eco.net) + "</small>";
        els.hudArmy.textContent = people(C.strength(G, G.player) * C.SOLDIERS / 100);
        els.hudMan.textContent = people(eco.pop);
        els.hudFood.innerHTML = fmt(n.food) + (n.food <= 0 ? ' <small class="neg">голод</small>' : "");
        els.hudCrisis.hidden = !(n.crisis > 0);
        els.hudStab.textContent = Math.round(n.stability);
        els.hudStab.className = n.stability < 25 ? "neg" : "";
        els.hud.classList.toggle("at-war", C.enemiesOf(G, G.player).length > 0);
        updateSpeedButtons();
    }

    function updateSpeedButtons() {
        els.pause.classList.toggle("active", paused);
        els.pause.innerHTML = paused ? '<svg class="g-i fill" viewBox="0 0 24 24"><path d="M7 4l13 8-13 8z"/></svg>' : '<svg class="g-i fill" viewBox="0 0 24 24"><path d="M6 4h4v16H6z M14 4h4v16h-4z"/></svg>';
        els.pause.setAttribute("aria-label", paused ? "Пустить время" : "Пауза");
        els.pause.title = paused ? "Пустить время (пробел)" : "Пауза (пробел)";
        document.querySelectorAll("[data-speed]").forEach(function (b) {
            b.classList.toggle("active", !paused && Number(b.getAttribute("data-speed")) === speed);
        });
        els.hud.classList.toggle("is-paused", paused);
    }

    function setPaused(v) {
        paused = v;
        if (v) {
            save();
        }
        updateSpeedButtons();
    }

    els.pause.addEventListener("click", function () {
        setPaused(!paused);
    });

    document.querySelectorAll("[data-speed]").forEach(function (b) {
        b.addEventListener("click", function () {
            const frac = hourFraction();
            speed = Number(b.getAttribute("data-speed"));
            acc = frac * hourMs();
            setPaused(false);
        });
    });


    document.addEventListener("keydown", function (e) {
        const tag = e.target && e.target.tagName;
        // Ctrl+A: выбрать все свои войска в поле
        if (mode === "play" && (e.ctrlKey || e.metaKey) && e.code === "KeyA" && tag !== "INPUT" && tag !== "TEXTAREA") {
            e.preventDefault();
            selectAllArmies();
        }
        if (mode === "play" && e.code === "Space" && els.overlay.hidden && tag !== "INPUT" && tag !== "BUTTON" && tag !== "TEXTAREA" && tag !== "A") {
            e.preventDefault();
            setPaused(!paused);
        }
        if (e.key === "Escape") {
            goBack();
        }
    });

    // Общий «назад»: Esc, кнопка «назад» телефона или браузера
    function goBack() {
        if (!els.overlay.hidden) {
            if (dialogBack) {
                dialogBack();
                return true;
            }
            return false;
        }
        if (sel) {
            clearSel();
            paintHighlight();
            return true;
        }
        if (!els.side.hidden && sidePanel !== "pick") {
            if (sideHistory.length) {
                sideGoBack();
            } else {
                closeSide();
            }
            return true;
        }
        if (mode === "play") {
            showGameMenu();
            return true;
        }
        return false;
    }

    // Кнопка «назад» на телефоне не уводит со страницы, а работает как «← Назад» в игре
    try {
        history.pushState({ g: 1 }, "");
        window.addEventListener("popstate", function () {
            if (goBack()) {
                history.pushState({ g: 1 }, "");
            } else {
                history.back();
            }
        });
    } catch (e) {}

    // События из движка: сражения, занятые деревни, стройки, урожай, правители
    function processEvents() {
        if (mode === "play") {
            updateNewsBadge();
        }
        const ev = G.events.splice(0, G.events.length);
        const meId = G.player;
        const S = G.geo.subs;
        ev.forEach(function (e) {
            if (e.type === "battle" || e.type === "field") {
                const sb = S[e.sub];
                const mineFight = meId >= 0 && (e.attacker === meId || e.defender === meId);
                if (!mineFight && !isVisible(sb.region)) {
                    return;
                }
                fx.push({ x: sb.x, y: sb.y, t: performance.now(), mine: e.attacker === meId || e.defender === meId });
                if (mineFight) {
                    sfx("battle");
                }
                if (fx.length > 40) {
                    fx.shift();
                }
                if (e.type === "battle") {
                    const p = G.provinces[e.pid];
                    if (e.attacker === meId) {
                        toast(e.won ? "Город " + p.name + " взят, вся область теперь ваша." : "Штурм города " + p.name + " отбит, войско разбито.");
                    } else if (e.defender === meId) {
                        toast(e.won ? "Мы потеряли город " + p.name + " и всю его область." : "Штурм города " + p.name + " отбит.");
                    }
                } else if (e.attacker === meId || e.defender === meId) {
                    const ours = (e.attacker === meId) === e.won;
                    toast("Битва у " + sb.name + ": " + (ours ? "победа." : "наше войско разбито."));
                }
            } else if (e.type === "occupied" && e.victim === meId && e.victim >= 0) {
                toast("Враг занял " + KIND[S[e.sub].kind].toLowerCase() + " " + S[e.sub].name + ".");
            } else if (e.type === "built" && e.owner === meId) {
                sfx("build");
                const p = G.provinces[e.pid];
                const what = { develop: "город вырос", fort: "стены построены", mine: "рудник построен", farm: "ферма построена", tport: "торговый порт построен, первый корабль вышел в море", wport: "военный порт построен, можно строить корабли" }[e.what];
                toast(p.name + ": " + what + ".");
            } else if (e.type === "civilwar") {
                if (e.nation === meId) {
                    sfx("alert");
                    toast("Гражданская война! Народ восстал: часть страны и войска ушла к мятежникам.");
                } else if (nationKnown(e.nation)) {
                    toast("Гражданская война в " + nation(e.nation).name + ".");
                }
                G.mapDirty = true;
            } else if (e.type === "agentBack" && e.owner === meId) {
                toast("Шпион вернулся домой из страны " + nation(e.target).name + ".");
            } else if (e.type === "genup" && e.owner === meId) {
                toast("Полководец " + e.name + " получил уровень " + e.level + ".");
            } else if (e.type === "weary") {
                toast(e.text);
                sfx("alert");
            } else if (e.type === "news") {
                toast(e.text);
            } else if (e.type === "gendied" && e.owner === meId) {
                toast("Полководец " + e.name + " погиб в бою.");
            } else if (e.type === "lowsupply" && e.owner === meId) {
                toast("Войску не хватает снабжения: оно голодает и теряет людей. Верните его ближе к своим землям.");
            } else if (e.type === "starved" && e.owner === meId) {
                toast("Войско в " + S[e.sub].name + " погибло от голода.");
            } else if (e.type === "seabattle") {
                const z = G.seas[e.sea];
                const mineFight = e.a === meId || e.b === meId;
                if (mineFight || seaVisible(e.sea)) {
                    fx.push({ x: z.x, y: z.y, t: performance.now(), mine: mineFight });
                }
                if (mineFight) {
                    const lost = e.a === meId ? e.la : e.lb;
                    const sunk = e.a === meId ? e.lb : e.la;
                    toast("Морской бой в " + z.name + ": потеряно кораблей " + lost + ", потоплено у врага " + sunk + ".");
                }
            } else if (e.type === "harvest") {
                toast("Урожай собран: +" + fmt(e.amount) + " провизии.");
            } else if (e.type === "crisis") {
                toast("Кризис: рядом война, а казна слабая. Доход упал.");
            } else if (e.type === "worldCrisis") {
                toast("Мировой кризис: слишком много войн.");
            } else if (e.type === "ruler" && e.nation === meId) {
                toast("Новый правитель: " + C.RULER_TITLE[me().gov] + " " + me().ruler.name + ".");
            }
        });
        if (ev.length) {
            draw();
        }
    }

    let pendingSeen = 0;
    let lastMonth = -1;
    let lastTime = 0;
    let lastMinute = -1;

    function frame(t) {
        requestAnimationFrame(frame);
        const dt = Math.min(250, t - (lastTime || t));
        lastTime = t;
        if (!G) {
            return;
        }
        // Плавная подсветка страны
        if (Math.abs(spot.alpha - spot.target) > 0.01) {
            spot.alpha += (spot.target - spot.alpha) * Math.min(1, dt / 120);
            needDraw = true;
        } else if (spot.alpha !== spot.target) {
            spot.alpha = spot.target;
            needDraw = true;
        }
        if (mode === "demo") {
            demoFrame(dt);
        }
        if (mode === "play" && !paused && !G.ended && els.overlay.hidden) {
            acc += dt;
            // Войска в пути и часы двигаются каждый кадр
            if (G.armies.some(function (a) { return a.path.length; })) {
                needDraw = true;
            }
            if (minuteNow() !== lastMinute) {
                lastMinute = minuteNow();
                els.hudYear.textContent = dateText();
            }
            const step = hourMs();
            let n = 0;
            while (acc >= step && n < 10) {
                acc -= step;
                C.advanceHour(G);
                n++;
                if (G.ended || G.pending.length > pendingSeen) {
                    break;
                }
            }
            if (n >= 10) {
                acc = 0;
            }
            if (n) {
                needDraw = true;
                refreshFog();
                processEvents();
                if (G.mapDirty || (G.dirtySubs && G.dirtySubs.size) || (G.dirtyRegions && G.dirtyRegions.size)) {
                    paintDirty();
                }
                updateHud();
                if (G.month !== lastMonth) {
                    lastMonth = G.month;
                    refreshSide();
                }
                if (sel && sel.kind === "army" && !armyById(sel.id)) {
                    clearSel();
                }
                if (sel && sel.kind === "group") {
                    pruneGroup();
                }
                if (performance.now() - lastSave > 5000) {
                    save();
                }
                if (G.ended) {
                    setPaused(true);
                    showEnd();
                } else if (G.pending.length > pendingSeen) {
                    showPending();
                }
            }
        }
        pendingSeen = Math.min(pendingSeen, G.pending.length);
        if (fx.length) {
            needDraw = true;
        }
        if (needDraw) {
            drawNow();
        }
    }
    requestAnimationFrame(frame);

    /* =====================================================
       ОКНА: ЗАПРОСЫ, МЕНЮ, НАЧАЛО И КОНЕЦ
       ===================================================== */

    // back — куда ведёт «← Назад» (кнопка сверху окна, Esc и кнопка «назад» телефона)
    let dialogBack = null;

    function openDialog(html, wide, back) {
        dialogBack = back || null;
        if (dialogBack) {
            html = '<div class="g-dlg-top"><button class="g-btn g-back" type="button" id="dlgBack">← Назад</button></div>' + html;
        }
        els.dialog.innerHTML = html;
        if (dialogBack) {
            $("dlgBack").addEventListener("click", function () {
                sfx("click");
                dialogBack();
            });
        }
        els.dialog.className = "g-dialog" + (wide ? " wide" : "");
        els.overlay.hidden = false;
        const first = els.dialog.querySelector("button, input");
        if (first) {
            first.focus();
        }
    }

    function closeDialog() {
        dialogBack = null;
        els.overlay.classList.remove("g-menu-bg");
        els.game.classList.remove("in-menu");
        els.overlay.hidden = true;
        els.dialog.innerHTML = "";
    }

    function requestText(r) {
        const from = esc(nation(r.from).name);
        if (r.type === "peace") {
            return from + " предлагает мир. Будет перемирие на 10 лет.";
        }
        if (r.type === "alliance") {
            return from + " предлагает союз: вы будете защищать друг друга.";
        }
        if (r.type === "nap") {
            return from + " предлагает пакт о ненападении на 15 лет.";
        }
        if (r.type === "call") {
            const against = esc(nation(r.against).name);
            return r.defensive
                ? "На вашего союзника " + from + " напала " + against + ". Вступить в войну? Если откажете, союз распадётся."
                : "Союзник " + from + " начал войну против " + against + " и просит помочь. Если откажете, отношения испортятся.";
        }
        return "";
    }

    function showPending() {
        pendingSeen = G.pending.length;
        if (!G.pending.length) {
            return;
        }
        let html = "<h3>Послы ждут ответа</h3><p class='g-note'>Время стоит, пока вы не ответите.</p>";
        G.pending.forEach(function (r, i) {
            html += '<div class="g-request">' + flag(r.from) + "<p>" + requestText(r) + "</p>" +
                '<div class="g-dialog-buttons"><button class="g-btn" data-req="' + i + '" data-yes="0">Отказать</button>' +
                '<button class="g-btn g-primary" data-req="' + i + '" data-yes="1">' + (r.type === "call" ? "Вступить" : "Принять") + "</button></div></div>";
        });
        openDialog(html);
        els.dialog.querySelectorAll("[data-req]").forEach(function (b) {
            b.addEventListener("click", function () {
                C.answerRequest(G, Number(b.getAttribute("data-req")), b.getAttribute("data-yes") === "1");
                afterAction();
                closeDialog();
                showPending();
            });
        });
    }

    els.menuButton.addEventListener("click", function () {
        showGameMenu();
    });

    function showGameMenu() {
        let html = "<h3>Меню игры</h3>";
        html += '<div class="g-menu">';
        html += '<button class="g-btn g-primary" id="mSave">Сохранить игру</button>';
        html += '<button class="g-btn" id="mLoad">Загрузить</button>';
        html += '<button class="g-btn" id="mSettings">Параметры</button>';
        html += '<button class="g-btn" id="mHelp">Как играть</button>';
        html += '<button class="g-btn" id="mNew">Новая игра</button>';
        html += '<button class="g-btn" id="mMain">Выйти в главное меню</button>';
        html += '<button class="g-btn" id="mClose">Вернуться в игру</button>';
        html += "</div><p class='g-note'>Игра сохраняется сама, только в этом браузере. Пока открыто меню, время стоит.</p>";
        openDialog(html, false, closeDialog);
        $("mHelp").addEventListener("click", function () {
            showHelp(backToMenu);
        });
        $("mSave").addEventListener("click", showSaveSlots);
        $("mLoad").addEventListener("click", showLoad);
        $("mSettings").addEventListener("click", showSettings);
        $("mMain").addEventListener("click", function () {
            save();
            closeDialog();
            startDemo();
            showMainMenu();
        });
        $("mNew").addEventListener("click", showNewGame);
        $("mClose").addEventListener("click", closeDialog);
    }

    function showHelp(back) {
        back = typeof back === "function" ? back : closeDialog;
        const html = "<h3>Как играть</h3>" +
            "<p><b>Время.</b> Оно идёт само. Кнопки наверху: пауза и скорость 1×, 2×, 3×, 5×. Пробел ставит паузу. Время идёт по часам и минутам: на 1× игровой час длится 10 минут, на 2× минуту, на 3× 10 секунд, на 5× секунду. Войска и стройки считаются в часах: переход к соседней деревне занимает несколько часов, стройка несколько дней. Пока открыто окно, время стоит.</p>" +
            "<p><b>Разделы наверху.</b> В правом углу «Меню», левее «Страна», «Дипломатия», «Новости» (что творится в мире), «Армия», «Экономика» и «Стройки». В «Стройках» весь мир темнеет и светятся только ваши города и постройки.</p>" +
            "<p><b>Карта.</b> Каждая область делится на мелкие провинции: город, посёлки и деревни. Приблизьте карту, чтобы увидеть их фигурками.</p>" +
            "<p><b>Войска.</b> Нажмите на своё войско, а потом туда, куда идти (на ПК можно правой кнопкой мыши). Перед кликом видны путь, дни и шансы. Войско идёт по деревням, чужие деревни занимает сразу (они в штриховку), а город нужно штурмовать: кто взял город, тот получает всю область. Войска, стоящие в поле, бьются с подошедшим врагом.</p>" +
            "<p><b>Много войск сразу.</b> На ПК зажмите левую кнопку мыши и протяните рамку: выберутся все ваши войска внутри. Shift+клик добавляет или убирает одно войско, раздел «Армия» наверху (или Ctrl+A) выбирает все войска в поле, делит их «50 / 50» и объединяет в одну армию. Карту двигайте правой кнопкой мыши или колёсиком. Выбранные войска можно отправить разом или «Объединить в одну армию».</p>" +
            "<p><b>Туман войны.</b> Видно только свои земли и соседние с ними провинции, земли союзников и места, где стоят ваши войска. Весь остальной мир закрыт туманом: там тоже воюют и строят, но этого не видно. Земли, где вы уже были, показаны по последним сведениям, а неизведанные пусты.</p>" +
            "<p><b>Шпионаж.</b> В «Дипломатии» можно заслать шпионов в любую страну. Если они не попадутся, целый год вы видите её земли, войска и казну. Если попадутся, отношения с этой страной испортятся.</p>" +
            "<p><b>Рода войск.</b> Мечники надёжны везде, копейщики держат конницу, лучники сильны в обороне, арбалетчики пробивают латы (нужен железный рудник), конница быстрая и мощная, но боится копий.</p>" +
            "<p><b>Войны.</b> Вольные земли можно занимать сразу. Чтобы напасть на страну, сначала объявите ей войну в «Дипломатии». Горы, холмы, лес и стены помогают защитникам. Война бьёт по слабым соседям: у них начинается кризис, а если войн много, приходит мировой кризис.</p>" +
            "<p><b>Народ и еда.</b> Урожай собирают осенью, народ и войско едят каждый месяц. Если провизии нет, начинается голод. Фермы дают больше урожая.</p>" +
            "<p><b>Полководцы и бои.</b> В начале у вас один полководец 0 уровня, новых можно нанять в «Державе». Назначьте его войску в поле: каждый уровень даёт +3% силы. Бои идут без случайностей: больше войско — побеждает; при равных силах побеждает тот, у кого полководец выше. Полководец растёт за победы, а в разгроме может погибнуть.</p>" +
            "<p><b>Стража.</b> В каждом городе есть стража: она не ходит в походы, сама растёт до предела и помогает при обороне. Стены и столица поднимают предел.</p>" +
            "<p><b>Снабжение.</b> Войско в своих и союзных землях всегда сыто. В чужих землях запасы тают, тем быстрее, чем дальше от своих границ и чем больше войско, чем край может прокормить. Полоска над войском показывает запас: зелёная — сыты, жёлтая — тает, красная — голод. Голодное войско теряет людей и бьётся слабее. Занятые деревни немного подкармливают войско.</p>" +
            "<p><b>Порты и флот.</b> В городе на берегу можно построить торговый порт и военный порт. Торговые корабли ходят в море и приносят монеты каждый год. Военный порт строит военные корабли: флот стоит в море, его можно водить кликом по морю. Флоты воюющих стран бьются, а если враг держит море сильнее вас, ваши порты на его берегу не торгуют. Свой флот у берега убирает слабость высадки.</p>" +
            "<p><b>Море не дорога.</b> Войско можно перевезти с берега на берег, но это стоит монет, а высадка слабее обычной атаки.</p>" +
            "<p><b>Города и стройки.</b> Нажмите на свою провинцию: можно нанять воинов, расширить город, построить стены или рудник. Стройка идёт несколько месяцев. Приблизьте карту, чтобы видеть дома, стены и леса строек.</p>" +
            "<p><b>Ресурсы.</b> Почти в каждой области есть ресурс (значок на карте). Стратегические: железо (сила войска, арбалетчики), лошади (без них конница вдвое дороже), лес (стройки быстрее, порты и корабли дешевле), камень (стены и города дешевле). Ценные: золото, серебро, алмазы, соль, пряности, шёлк, вино, меха — монеты и довольство народа. Рыба даёт еду. Чтобы добывать, нужна постройка в области. Чего нет, можно получить по торговому договору со страной, которая это добывает.</p>" +
            "<p><b>Торговля.</b> Мир живёт торговлей: без договоров и портов доход ниже. Торговые пути видны на карте: свои золотые с караваном, чужие цветом страны. Война не рвёт торговлю с другими странами, но если враг займёт область на пути или встанет там войском, путь перерезан (красный пунктир) и договор ничего не даёт.</p>" +
            "<p><b>Довольство народа.</b> Настроение от −100 до +100 (в панели наверху). Его поднимают торговля, ценные товары, еда и порядок, опускают войны, голод, кризис и слишком большая страна. При −100 начинается гражданская война: около 40% страны и войска уходит к мятежникам.</p>" +
            "<p><b>Дипломатия по разделам.</b> У каждой страны есть разделы: «Отношения» (подарки, шпионы), «Торговля» (торговый договор приносит монеты обеим странам), «Союз» (союз и пакт) и «Война». Во время войны остаются только мирные переговоры: простой мир, мир за выкуп или, если побеждаете, мир с данью.</p>" +
            "<p><b>Дипломатия.</b> Выберите страну: она засветится, остальные потемнеют. Там видно правителя, строй и экономику. Подарки улучшают отношения, союзники защищают друг друга, пакт запрещает нападать.</p>" +
            "<p><b>Держава.</b> Порядок падает в войнах и в слишком большой стране. Если он ниже 25, провинции могут восстать. Правители стареют и сменяются, в республиках бывают выборы.</p>" +
            '<div class="g-dialog-buttons"><button class="g-btn g-primary" id="hClose">Понятно</button></div>';
        openDialog(html, true, back);
        $("hClose").addEventListener("click", back);
    }

    // Начальный экран
    /* ---------- Главное меню: на фоне сами играют боты ---------- */

    let demoAcc = 0;
    let demoT = 0;

    function startDemo() {
        fogEnabled = false;
        visible = null;
        const seed = Math.floor(Math.random() * 2147483647);
        G = C.createGame(seed, "medium", 1100 + Math.floor(Math.random() * 5) * 100);
        G.player = -1;
        G.sandbox = true;
        // Пара лет заранее, чтобы на фоне уже шли войны
        C.simulateYear(G);
        C.simulateYear(G);
        G.events.length = 0;
        prepareBase();
        paintMap();
        mode = "demo";
        sel = null;
        selected = -1;
        els.hud.hidden = true;
        els.hint.hidden = true;
        closeSide();
        resizeCanvas();
        fitView();
        const rect = els.mapWrap.getBoundingClientRect();
        view.s = Math.max(view.s * 1.6, rect.height / G.geo.H * 1.2);
        clampView();
        demoAcc = 0;
        demoT = 0;
        draw();
    }

    // Фон меню: время летит, камера медленно плывёт над картой
    function demoFrame(dt) {
        demoAcc += dt;
        demoT += dt;
        let n = 0;
        while (demoAcc >= 30 && n < 30) {
            demoAcc -= 30;
            C.advanceHour(G);
            n++;
        }
        if (n) {
            processEvents();
            G.pending.length = 0;
            if (G.mapDirty || (G.dirtySubs && G.dirtySubs.size) || (G.dirtyRegions && G.dirtyRegions.size)) {
                paintDirty();
            }
        }
        if (G.ended) {
            startDemo();
            return;
        }
        const rect = els.mapWrap.getBoundingClientRect();
        const w = G.geo.W * view.s;
        const h = G.geo.H * view.s;
        const k = demoT / 60000;
        view.tx = (rect.width - w) / 2 + Math.sin(k * 2.1) * Math.max(0, (w - rect.width) / 2);
        view.ty = (rect.height - h) / 2 + Math.cos(k * 1.4) * Math.max(0, (h - rect.height) / 2);
        needDraw = true;
    }

    // Назад из окон меню: в главное меню или в меню игры
    function backToMenu() {
        if (mode === "demo" || mode === "none") {
            showMainMenu();
        } else {
            showGameMenu();
        }
    }

    function showMainMenu() {
        setPaused(true);
        if (mode !== "demo") {
            startDemo();
        }
        const saved = hasSave();
        // Герб: корона над скрещёнными мечами, светится белым
        let html = '<span class="g-emblem" aria-hidden="true"><svg viewBox="0 0 64 64">' +
            '<path d="M14 26l8 7 10-14 10 14 8-7-4 18H18z"/><path d="M18 48h28"/><circle cx="32" cy="34" r="2.4"/>' +
            '<circle cx="14" cy="24" r="2"/><circle cx="32" cy="16" r="2"/><circle cx="50" cy="24" r="2"/>' +
            '<path d="M10 58l16-12M54 58L38 46M8 56l4 4M56 56l-4 4"/></svg></span>' +
            '<div class="g-title">Столетия</div>' +
            '<p class="g-sub">Геополитическая стратегия: державы, торговля, войны и союзы. Пока вы в меню, мир на фоне живёт сам.</p>';
        html += '<div class="g-menu g-main-menu">';
        if (saved) {
            html += '<button class="g-btn g-primary g-wide" id="mmContinue">▶ Продолжить игру</button>';
        }
        html += '<button class="g-btn g-wide' + (saved ? "" : " g-primary") + '" id="mmNew">Новая игра</button>';
        html += '<button class="g-btn g-wide" id="mmLoad">Загрузить</button>';
        html += '<button class="g-btn g-wide" id="mmSettings">Параметры</button>';
        html += '<button class="g-btn g-wide" id="mmHelp">Как играть</button>';
        html += '<button class="g-btn g-wide" id="mmSupport">Поддержка</button>';
        html += '<a class="g-btn g-wide g-link" href="https://yokire.vercel.app/">Главный сайт</a>';
        html += "</div>";
        openDialog(html);
        els.overlay.classList.add("g-menu-bg");
        menuSongEnter();
        els.game.classList.add("in-menu");
        if (saved) {
            $("mmContinue").addEventListener("click", function () {
                const g = loadSave();
                if (!g) {
                    toast("Сохранение повреждено. Начните новую игру.");
                    return;
                }
                closeDialog();
                beginPlay(g);
            });
        }
        $("mmNew").addEventListener("click", showNewGame);
        $("mmLoad").addEventListener("click", showLoad);
        $("mmSettings").addEventListener("click", showSettings);
        $("mmHelp").addEventListener("click", function () {
            showHelp();
            const b = $("hClose");
            if (b && mode === "demo") {
                b.addEventListener("click", showMainMenu);
            }
        });
        $("mmSupport").addEventListener("click", showSupport);
    }

    // Загрузить: автосохранение и ячейки
    function showLoad() {
        let html = "<h3>Загрузить игру</h3>";
        html += '<div class="g-slots">';
        if (hasSave()) {
            html += '<div class="g-slot"><div><b>Автосохранение</b><small>последняя игра</small></div>' +
                '<button class="g-btn g-primary" data-load="auto">Загрузить</button></div>';
        }
        let any = hasSave();
        for (let i = 1; i <= SLOTS; i++) {
            const info = slotInfo(i);
            if (!info) {
                html += '<div class="g-slot empty"><div><b>Ячейка ' + i + "</b><small>пусто</small></div></div>";
                continue;
            }
            any = true;
            html += '<div class="g-slot"><div><b><span class="g-flag" style="background:' + esc(info.color) + '"></span> ' + esc(info.nation) + "</b><small>" +
                esc(info.date) + " · сохранено " + esc(info.saved) + "</small></div>" +
                '<div class="g-slot-btns"><button class="g-btn g-primary" data-load="' + i + '">Загрузить</button>' +
                '<button class="g-btn g-danger" data-del="' + i + '">✕</button></div></div>';
        }
        html += "</div>";
        if (!any) {
            html += '<p class="g-note">Сохранений пока нет. В игре откройте «Меню» → «Сохранить игру».</p>';
        }
        html += '<button class="g-btn g-link" id="lBack">← Назад</button>';
        openDialog(html, true, backToMenu);
        $("lBack").addEventListener("click", backToMenu);
        els.dialog.querySelectorAll("[data-load]").forEach(function (b) {
            b.addEventListener("click", function () {
                const k = b.getAttribute("data-load");
                let g = null;
                if (k === "auto") {
                    g = loadSave();
                } else {
                    const info = slotInfo(Number(k));
                    try {
                        g = info ? C.deserialize(info.data) : null;
                    } catch (e) {
                        g = null;
                    }
                }
                if (!g) {
                    toast("Сохранение повреждено.");
                    return;
                }
                closeDialog();
                beginPlay(g);
                toast("Игра загружена.");
            });
        });
        els.dialog.querySelectorAll("[data-del]").forEach(function (b) {
            b.addEventListener("click", function () {
                try {
                    localStorage.removeItem(slotKey(Number(b.getAttribute("data-del"))));
                } catch (e) {}
                showLoad();
            });
        });
    }

    // Сохранить в ячейку (из меню игры)
    function showSaveSlots() {
        let html = "<h3>Сохранить игру</h3>";
        html += '<div class="g-slots">';
        for (let i = 1; i <= SLOTS; i++) {
            const info = slotInfo(i);
            html += '<div class="g-slot' + (info ? "" : " empty") + '"><div><b>Ячейка ' + i + (info ? ": " + esc(info.nation) : "") + "</b><small>" +
                (info ? esc(info.date) + " · " + esc(info.saved) : "пусто") + "</small></div>" +
                '<button class="g-btn g-primary" data-save="' + i + '">' + (info ? "Перезаписать" : "Сохранить") + "</button></div>";
        }
        html += "</div>";
        html += '<button class="g-btn g-link" id="ssBack">← Назад</button>';
        openDialog(html, true, showGameMenu);
        $("ssBack").addEventListener("click", showGameMenu);
        els.dialog.querySelectorAll("[data-save]").forEach(function (b) {
            b.addEventListener("click", function () {
                const ok = saveToSlot(Number(b.getAttribute("data-save")));
                toast(ok ? "Игра сохранена в ячейку " + b.getAttribute("data-save") + "." : "Не получилось сохранить.");
                if (ok) {
                    sfx("coin");
                    closeDialog();
                }
            });
        });
    }

    // Параметры: звук и разрешение
    function showSettings() {
        let html = "<h3>Параметры</h3>";
        html += '<div class="g-group">Звук</div>';
        html += '<label class="g-check"><input type="checkbox" id="stSound"' + (settings.sound ? " checked" : "") + "> Звуки игры</label>";
        html += '<label class="g-range-label" for="stVol">Громкость: <b id="stVolTxt">' + Math.round(settings.volume * 100) + "%</b></label>" +
            '<input class="g-range" type="range" id="stVol" min="0" max="100" value="' + Math.round(settings.volume * 100) + '">';
        html += '<div class="g-group">Разрешение карты</div><div class="g-sizes">';
        [["high", "Высокое", "чётко, как экран"], ["medium", "Среднее", "баланс"], ["low", "Низкое", "быстрее на слабых"]].forEach(function (q) {
            html += '<button class="g-size-btn' + (settings.quality === q[0] ? " active" : "") + '" data-q="' + q[0] + '"><b>' + q[1] + "</b><small>" + q[2] + "</small></button>";
        });
        html += "</div>";
        html += '<div class="g-group">Музыка</div>';
        html += '<label class="g-check"><input type="checkbox" id="stMusic"' + (settings.music ? " checked" : "") + "> Музыка</label>";
        html += '<label class="g-range-label" for="stMVol">Вся музыка: <b id="stMVolTxt">' + Math.round(settings.musicVolume * 100) + "%</b></label>" +
            '<input class="g-range" type="range" id="stMVol" min="0" max="100" value="' + Math.round(settings.musicVolume * 100) + '">';
        html += '<label class="g-range-label" for="stPVol">Мирная тема (скрипка и пианино): <b id="stPVolTxt">' + Math.round(settings.peaceVolume * 100) + "%</b></label>" +
            '<input class="g-range" type="range" id="stPVol" min="0" max="100" value="' + Math.round(settings.peaceVolume * 100) + '">';
        html += '<label class="g-range-label" for="stWVol">Военная тема (барабаны, медь, скрипки): <b id="stWVolTxt">' + Math.round(settings.warVolume * 100) + "%</b></label>" +
            '<input class="g-range" type="range" id="stWVol" min="0" max="100" value="' + Math.round(settings.warVolume * 100) + '">';
        html += '<p class="g-note">В мирное время играют скрипка и пианино. Когда начинается война, музыка плавно переходит в эпическую военную тему.</p>';
        html += '<div class="g-group">Своя песня для главного меню</div>';
        html += row("Сейчас", menuSong ? esc(menuSong.name) : "нет, играет музыка игры");
        html += '<div class="g-actions"><label class="g-btn g-primary g-file">Выбрать песню<input type="file" id="stSong" accept="audio/*" hidden></label>' +
            (menuSong ? '<button class="g-btn" id="stSongDel">Убрать песню</button>' : "") + "</div>";
        if (menuSong) {
            html += '<div class="g-row"><span>Начинать с (мин:сек)</span><span><input class="g-input" id="stSongAt" style="width:5.5em" value="' + fmtTime(settings.songStart || 0) + '"></span></div>';
            html += '<div class="g-actions"><button class="g-btn" id="stSongHere">Взять текущий момент</button><button class="g-btn" id="stSongTry">Послушать с этого места</button></div>';
            html += '<p class="g-note">Укажите лучший момент песни, например 1:05. В меню она будет начинаться с него и по кругу возвращаться к нему. Можно включить песню, дождаться нужного места и нажать «Взять текущий момент».</p>';
        }
        html += '<p class="g-note">Выберите аудиофайл (mp3 и другие) у себя на устройстве. Он хранится только в этом браузере, никуда не отправляется и играет только у вас — в главном меню. В самой игре звучит музыка игры.</p>';
        html += '<div class="g-group">Карта</div>';
        html += '<label class="g-check"><input type="checkbox" id="stPaper"' + (settings.paper ? " checked" : "") + "> Бумажная карта (пергамент, сетка, роза ветров)</label>";
        html += '<label class="g-check"><input type="checkbox" id="stContours"' + (settings.contours ? " checked" : "") + "> Линии высот (как на контурной карте)</label>";
        html += '<p class="g-note">Без линий области чище и лучше видны.</p>';
        html += '<div class="g-group">Экран</div><div class="g-actions">';
        html += '<button class="g-btn" id="stFull">' + (document.fullscreenElement ? "Выйти из полного экрана" : "Полный экран") + "</button>";
        html += "</div>";
        html += '<button class="g-btn g-link" id="stBack">← Назад</button>';
        openDialog(html, false, backToMenu);
        $("stBack").addEventListener("click", backToMenu);
        $("stSound").addEventListener("change", function (e) {
            settings.sound = e.target.checked;
            saveSettings();
            sfx("click");
        });
        $("stVol").addEventListener("input", function (e) {
            settings.volume = Number(e.target.value) / 100;
            $("stVolTxt").textContent = e.target.value + "%";
            saveSettings();
        });
        $("stPaper").addEventListener("change", function (e) {
            settings.paper = e.target.checked;
            saveSettings();
            draw();
        });
        $("stContours").addEventListener("change", function (e) {
            settings.contours = e.target.checked;
            saveSettings();
            if (G && mapCanvas) {
                prepareBase();
                paintMap();
                draw();
            }
        });
        $("stMusic").addEventListener("change", function (e) {
            settings.music = e.target.checked;
            saveSettings();
            if (settings.music) {
                startMusic();
                if (mode === "demo") {
                    menuSongEnter();
                }
            } else {
                stopMusic();
                songEl.pause();
            }
        });
        $("stSong").addEventListener("change", function (e) {
            const file = e.target.files && e.target.files[0];
            if (!file) {
                return;
            }
            if (file.size > 40 * 1024 * 1024) {
                toast("Файл слишком большой: нужен меньше 40 МБ.");
                return;
            }
            settings.songStart = 0;
            saveSettings();
            saveMenuSong(file, function () {
                toast("Песня для меню: " + file.name);
                if (mode === "demo") {
                    menuSongEnter();
                }
                showSettings();
            });
        });
        if ($("stSongAt")) {
            $("stSongAt").addEventListener("change", function (e) {
                const t = parseTime(e.target.value);
                if (t === null) {
                    e.target.value = fmtTime(settings.songStart || 0);
                    return;
                }
                settings.songStart = t;
                saveSettings();
                e.target.value = fmtTime(t);
            });
            $("stSongHere").addEventListener("click", function () {
                if (!songEl.paused || songEl.currentTime > 0) {
                    settings.songStart = Math.floor(songEl.currentTime);
                    saveSettings();
                    $("stSongAt").value = fmtTime(settings.songStart);
                }
            });
            $("stSongTry").addEventListener("click", function () {
                songWanted = true;
                songEl.pause();
                menuSongEnter();
            });
        }
        if ($("stSongDel")) {
            $("stSongDel").addEventListener("click", function () {
                removeMenuSong(showSettings);
            });
        }
        $("stPVol").addEventListener("input", function (e) {
            setThemeVolume("peace", Number(e.target.value) / 100);
            $("stPVolTxt").textContent = e.target.value + "%";
            saveSettings();
        });
        $("stWVol").addEventListener("input", function (e) {
            setThemeVolume("war", Number(e.target.value) / 100);
            $("stWVolTxt").textContent = e.target.value + "%";
            saveSettings();
        });
        $("stMVol").addEventListener("input", function (e) {
            setMusicVolume(Number(e.target.value) / 100);
            songEl.volume = Math.min(1, settings.musicVolume * 1.6);
            if (!songEl.paused) {
                musicDuck(true);
            }
            $("stMVolTxt").textContent = e.target.value + "%";
            saveSettings();
        });
        $("stVol").addEventListener("change", function () {
            sfx("build");
        });
        els.dialog.querySelectorAll("[data-q]").forEach(function (b) {
            b.addEventListener("click", function () {
                settings.quality = b.getAttribute("data-q");
                saveSettings();
                els.dialog.querySelectorAll("[data-q]").forEach(function (x) {
                    x.classList.toggle("active", x === b);
                });
                resizeCanvas();
            });
        });
        $("stFull").addEventListener("click", function () {
            try {
                if (document.fullscreenElement) {
                    document.exitFullscreen();
                } else {
                    document.documentElement.requestFullscreen();
                }
            } catch (e) {}
            setTimeout(showSettings, 300);
        });
    }

    function toggleTheme() {
        const root = document.documentElement;
        const t = root.getAttribute("data-theme") === "light" ? "dark" : "light";
        root.setAttribute("data-theme", t);
        const meta = document.querySelector('meta[name="theme-color"]');
        if (meta) {
            meta.setAttribute("content", t === "light" ? "#f5f6fb" : "#0a0b10");
        }
        try {
            localStorage.setItem("siteTheme", t);
        } catch (e) {}
    }

    // Поддержка: сообщение уходит разработчику в базу (Supabase, таблица game_feedback)
    const FEEDBACK_URL = "https://ynfbaomylyabvsxlskjm.supabase.co/rest/v1/game_feedback";
    const FEEDBACK_KEY = "sb_publishable_dckvAtttmtNnGTgh7bWv2Q_ZD8mHGDj";

    function showSupport() {
        let html = "<h3>Поддержка</h3>";
        html += '<p class="g-note">Нашли ошибку, есть идея или просто хотите что-то сказать? Напишите — сообщение придёт разработчику игры.</p>';
        html += '<label class="g-range-label" for="spName">Имя (можно не писать)</label>';
        html += '<input class="g-input" id="spName" maxlength="40" placeholder="Аноним">';
        html += '<label class="g-range-label" for="spText">Сообщение</label>';
        html += '<textarea class="g-input g-textarea" id="spText" maxlength="1000" rows="5" placeholder="Например: в дипломатии не хватает…"></textarea>';
        html += '<div class="g-answer" id="spAnswer" hidden></div>';
        html += '<div class="g-dialog-buttons"><button class="g-btn" id="spBack">← Назад</button><button class="g-btn g-primary" id="spSend">Отправить</button></div>';
        openDialog(html, false, backToMenu);
        $("spBack").addEventListener("click", backToMenu);
        $("spSend").addEventListener("click", function () {
            const text = $("spText").value.trim();
            const name = $("spName").value.trim().slice(0, 40);
            const ans = $("spAnswer");
            if (text.length < 3) {
                ans.textContent = "Напишите хотя бы пару слов.";
                ans.className = "g-answer bad";
                ans.hidden = false;
                return;
            }
            $("spSend").disabled = true;
            $("spSend").textContent = "Отправляем…";
            fetch(FEEDBACK_URL, {
                method: "POST",
                headers: {
                    "Content-Type": "application/json",
                    apikey: FEEDBACK_KEY,
                    Authorization: "Bearer " + FEEDBACK_KEY,
                    Prefer: "return=minimal"
                },
                body: JSON.stringify({ name: name || null, message: text.slice(0, 1000), game: "stoletiya" })
            }).then(function (r) {
                if (!r.ok) {
                    throw new Error(String(r.status));
                }
                ans.textContent = "Спасибо! Сообщение отправлено разработчику.";
                ans.className = "g-answer good";
                ans.hidden = false;
                $("spText").value = "";
                sfx("coin");
            }).catch(function () {
                ans.textContent = "Не получилось отправить. Проверьте интернет и попробуйте позже.";
                ans.className = "g-answer bad";
                ans.hidden = false;
            }).finally(function () {
                if ($("spSend")) {
                    $("spSend").disabled = false;
                    $("spSend").textContent = "Отправить";
                }
            });
        });
    }

    function showNewGame() {
        setPaused(true);
        const saved = false;
        let html = '<h3>Новая игра</h3>';
        html += '<div class="g-group">Размер мира</div><div class="g-sizes">';
        Object.keys(C.SIZES).forEach(function (k) {
            const S = C.SIZES[k];
            html += '<button class="g-size-btn' + (k === "medium" ? " active" : "") + '" data-size="' + k + '"><b>' + esc(S.name) +
                "</b><small>" + S.nations + " держав, ~" + S.provinces + " провинций</small></button>";
        });
        html += "</div>";
        html += '<div class="g-group">Режим</div><div class="g-sizes two">';
        html += '<button class="g-size-btn active" data-mode="century"><b>Столетие</b><small>сто лет, потом итоги</small></button>';
        html += '<button class="g-size-btn" data-mode="sandbox"><b>Песочница</b><small>без конца, стройте и воюйте</small></button>';
        html += "</div>";
        html += '<button class="g-btn g-primary g-wide" id="sNew">Создать новый мир</button>';
        if (hasSave()) {
            html += '<p class="g-note">Автосохранение заменится новой игрой. Чтобы не потерять партию, сохраните её в ячейку через меню игры.</p>';
        }
        html += '<button class="g-btn g-link" id="sBack">← Назад</button>';
        openDialog(html, false, backToMenu);
        $("sBack").addEventListener("click", backToMenu);
        let size = "medium";
        let sandbox = false;
        els.dialog.querySelectorAll("[data-size]").forEach(function (b) {
            b.addEventListener("click", function () {
                size = b.getAttribute("data-size");
                els.dialog.querySelectorAll("[data-size]").forEach(function (x) {
                    x.classList.toggle("active", x === b);
                });
            });
        });
        els.dialog.querySelectorAll("[data-mode]").forEach(function (b) {
            b.addEventListener("click", function () {
                sandbox = b.getAttribute("data-mode") === "sandbox";
                els.dialog.querySelectorAll("[data-mode]").forEach(function (x) {
                    x.classList.toggle("active", x === b);
                });
            });
        });
        if (saved) {
            $("sContinue").addEventListener("click", function () {
                const g = loadSave();
                if (!g) {
                    toast("Сохранение повреждено. Создайте новый мир.");
                    return;
                }
                closeDialog();
                beginPlay(g);
            });
        }
        $("sNew").addEventListener("click", function () {
            $("sNew").disabled = true;
            $("sNew").textContent = "Создаём мир…";
            setTimeout(function () {
                newWorld(size, sandbox);
            }, 30);
        });
    }

    function newWorld(size, sandbox) {
        fogEnabled = false;
        visible = null;
        const seed = Math.floor(Math.random() * 2147483647);
        G = C.createGame(seed, size, 1000 + Math.floor(Math.random() * 6) * 100);
        G.sandbox = Boolean(sandbox);
        prepareBase();
        paintMap();
        mode = "pick";
        pickNation = -1;
        selected = -1;
        sel = null;
        closeDialog();
        els.hud.hidden = true;
        resizeCanvas();
        startView(-1);
        paintHighlight();
        showPickPanel();
        els.hint.innerHTML = "Выберите державу: нажмите на страну на карте.";
        els.hint.hidden = false;
    }

    function showPickPanel() {
        let html = "";
        if (pickNation < 0) {
            html += '<p class="g-note">Нажмите на любую страну на карте. Небольшая страна в окружении сильных соседей сложнее, большая на своём материке проще.</p>';
        } else {
            const n = nation(pickNation);
            html += '<div class="g-owner">' + flag(pickNation) + "<span>" + esc(n.name) + "</span></div>";
            html += rulerBlock(pickNation);
            html += row("Строй", esc(C.GOVS[n.gov].name) + " · " + esc(C.GOVS[n.gov].note));
            html += row("Провинции", C.ownedBy(G, pickNation).length);
            html += row("Войско", men(C.strength(G, pickNation)));
            html += row("Столица", esc(G.provinces[n.capital].name));
            const res = C.ownedBy(G, pickNation).filter(function (p) { return p.res; }).map(function (p) { return C.RESOURCES[p.res].name.toLowerCase(); });
            html += row("Ресурсы", res.length ? esc(res.join(", ")) : "нет");
            const nbs = G.nations.filter(function (m) { return m.alive && m.id !== pickNation && C.areNeighbors(G, pickNation, m.id); }).map(function (m) { return m.name; });
            html += row("Соседи", nbs.length ? esc(nbs.join(", ")) : "нет, вокруг море и вольные земли");
            html += '<div class="g-actions"><button class="g-btn g-primary" id="pickGo">Играть за эту страну</button></div>';
        }
        html += '<div class="g-actions"><button class="g-btn" id="pickRandom">Случайная страна</button><button class="g-btn" id="pickNewWorld">Другой мир</button></div>';
        openSide("pick", "Выбор державы", html);
        els.sideClose.hidden = true;
        if ($("pickGo")) {
            $("pickGo").addEventListener("click", function () {
                startAs(pickNation);
            });
        }
        $("pickRandom").addEventListener("click", function () {
            const alive = G.nations.filter(function (n) { return n.alive; });
            pickNation = alive[Math.floor(Math.random() * alive.length)].id;
            setSpot(pickNation);
            centerOn(nation(pickNation).capital, true);
            showPickPanel();
        });
        $("pickNewWorld").addEventListener("click", showNewGame);
    }

    function startAs(id) {
        if (G.player >= 0 && G.nations[G.player]) {
            G.nations[G.player].isPlayer = false;
        }
        G.player = id;
        G.nations[id].isPlayer = true;
        G.ended = null;
        C.addLog(G, "Вы правите: " + G.nations[id].name + ".", "info", [id]);
        els.sideClose.hidden = false;
        beginPlay(G, true);
        showHelp();
    }

    function beginPlay(g, fresh) {
        menuSongLeave();
        G = g;
        newsSeen = G.logTotal || G.log.length;
        fogEnabled = true;
        visible = null;
        if (!fresh) {
            prepareBase();
        }
        paintMap();
        mode = "play";
        pickNation = -1;
        selected = -1;
        sel = null;
        els.hint.hidden = true;
        els.sideClose.hidden = false;
        closeSide();
        setSpot(-1);
        spot.alpha = 0;
        setPaused(true);
        lastMonth = G.month;
        pendingSeen = 0;
        updateHud();
        resizeCanvas();
        startView(me().capital);
        paintHighlight();
        save();
        toast("Время на паузе. Нажмите 1×, чтобы оно пошло.");
        if (G.ended) {
            showEnd();
        } else if (!fresh) {
            showPending();
        }
    }

    function showEnd() {
        const end = G.ended;
        if (!end) {
            return;
        }
        let html = "";
        if (end.type === "defeat") {
            html += '<div class="g-title small">Держава пала</div><p>' + esc(nation(G.player).name) + " исчезла с карты в " + G.year + " году.</p>";
        } else if (end.type === "victory") {
            html += '<div class="g-title small">Победа!</div><p>Ваша держава владеет большей частью мира. ' + G.year + " год.</p>";
        } else {
            html += '<div class="g-title small">Прошло столетие</div><p>Итоги ' + G.year + " года.</p>";
        }
        const rank = C.ranking(G).slice(0, 8);
        html += '<table class="g-table"><thead><tr><th>#</th><th>Держава</th><th>Пров.</th><th>Очки</th></tr></thead><tbody>';
        rank.forEach(function (r, i) {
            html += "<tr" + (r.id === G.player ? ' class="me"' : "") + "><td>" + (i + 1) + "</td><td>" + flag(r.id) + " " + esc(nation(r.id).name) +
                "</td><td>" + r.provinces + "</td><td>" + r.score + "</td></tr>";
        });
        html += "</tbody></table>";
        html += '<div class="g-dialog-buttons">';
        if (end.type === "century") {
            html += '<button class="g-btn" id="eGoOn">Играть дальше</button>';
        }
        if (end.type === "defeat") {
            html += '<button class="g-btn" id="eOther">Играть за другую страну</button>';
        }
        html += '<button class="g-btn g-primary" id="eNew">Новая игра</button></div>';
        openDialog(html, true);
        if ($("eGoOn")) {
            $("eGoOn").addEventListener("click", function () {
                G.ended = null;
                save();
                closeDialog();
            });
        }
        if ($("eOther")) {
            $("eOther").addEventListener("click", function () {
                G.ended = null;
                closeDialog();
                mode = "pick";
                fogEnabled = false;
                refreshFog();
                paintDirty();
                els.hud.hidden = true;
                pickNation = -1;
                clearSel();
                showPickPanel();
                els.hint.innerHTML = "Выберите державу: нажмите на страну на карте.";
                els.hint.hidden = false;
            });
        }
        $("eNew").addEventListener("click", function () {
            try {
                localStorage.removeItem(SAVE_KEY);
            } catch (e) {}
            showNewGame();
        });
    }

    /* ---------- Запуск ---------- */

    resizeCanvas();
    showMainMenu();
})();
