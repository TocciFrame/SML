// Slides the navbar up out of view while scrolling, and back down again
// when you scroll the other way.

const HIDE_ON = 'down'; // 'down' = hide while scrolling down, show on scroll up. 'up' = the opposite.
const MIN_MOVE = 6;     // ignore tiny scrolls (px)
const ALWAYS_SHOW_NEAR_TOP = 80; // always visible this close to the top (px)

let header = null;
let lastY = 0;
let ticking = false;

function update() {
    ticking = false;
    if (!header) return;

    const y = window.scrollY;
    const dy = y - lastY;
    if (Math.abs(dy) < MIN_MOVE) return;
    lastY = y;

    const scrollingDown = dy > 0;
    let hide = HIDE_ON === 'down' ? scrollingDown : !scrollingDown;

    const menuOpen = header.querySelector('[aria-expanded="true"]') !== null;
    if (y < ALWAYS_SHOW_NEAR_TOP || menuOpen) hide = false;

    header.dataset.hidden = hide ? 'true' : 'false';
}

function onScroll() {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(update);
}

export function init(el) {
    header = el;
    lastY = window.scrollY;
    window.addEventListener('scroll', onScroll, { passive: true });
}

export function dispose() {
    window.removeEventListener('scroll', onScroll);
    header = null;
}