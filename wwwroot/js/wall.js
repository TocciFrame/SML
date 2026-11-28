// Drag notes, pan the wall, glide to a note, and report the view center.
let board = null;
let dotnet = null;
let zTop = 100;
let drag = null;
let pan = null;

const scaleOf = () => {
    const c = board.querySelector('.wall-canvas');
    return c.getBoundingClientRect().width / c.offsetWidth || 1;
};

export function init(ref) {
    dispose();
    dotnet = ref;
    board = document.querySelector('.wall-board');
    if (board) board.addEventListener('pointerdown', down);
}

export function dispose() {
    if (board) board.removeEventListener('pointerdown', down);
    board = null;
    dotnet = null;
}

function down(e) {
    if (e.button !== 0 || e.target.closest('button, input, textarea')) return;
    const note = e.target.closest('.wall-note');

    if (note) {
        const tops = [...board.querySelectorAll('.wall-note')].map(n => +n.style.zIndex || 0);
        zTop = Math.max(zTop, ...tops) + 1;
        note.style.zIndex = zTop;
        note.classList.add('dragging');
        drag = { note, x: e.clientX, y: e.clientY, l: note.offsetLeft, t: note.offsetTop, s: scaleOf() };
    } else {
        pan = { x: e.clientX, y: e.clientY, l: board.scrollLeft, t: board.scrollTop };
        board.classList.add('panning');
    }

    board.setPointerCapture(e.pointerId);
    board.addEventListener('pointermove', move);
    board.addEventListener('pointerup', up);
    board.addEventListener('pointercancel', up);
}

function move(e) {
    if (drag) {
        drag.note.style.left = Math.max(0, drag.l + (e.clientX - drag.x) / drag.s) + 'px';
        drag.note.style.top = Math.max(0, drag.t + (e.clientY - drag.y) / drag.s) + 'px';
    } else if (pan) {
        board.scrollLeft = pan.l - (e.clientX - pan.x);
        board.scrollTop = pan.t - (e.clientY - pan.y);
    }
}

function up(e) {
    board.removeEventListener('pointermove', move);
    board.removeEventListener('pointerup', up);
    board.removeEventListener('pointercancel', up);

    if (drag) {
        const n = drag.note;
        n.classList.remove('dragging');
        dotnet?.invokeMethodAsync('OnMoved', +n.dataset.id, n.offsetLeft, n.offsetTop, +n.style.zIndex);
        drag = null;
    }
    pan = null;
    board.classList.remove('panning');
    try { board.releasePointerCapture(e.pointerId); } catch { }
}

// smooth animation to a note
export function glideTo(id) {
    const el = document.getElementById(id);
    if (!el || !board) return;
    const s = scaleOf();
    board.scrollTo({
        left: Math.max(0, (el.offsetLeft + el.offsetWidth / 2) * s - board.clientWidth / 2),
        top: Math.max(0, (el.offsetTop + el.offsetHeight / 2) * s - board.clientHeight / 2),
        behavior: 'smooth'
    });
}

// center of what you are looking at, in wall coordinates
export function viewCenter() {
    const s = scaleOf();
    return [
        Math.round((board.scrollLeft + board.clientWidth / 2) / s),
        Math.round((board.scrollTop + board.clientHeight / 2) / s)
    ];
}