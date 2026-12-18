/**
 * Morphs that play: a drawing that springs from what it shows to the next source when told, as
 * a button's icon does when it's pressed. Told to go back mid-way, it turns back from where it is,
 * at the speed it was going; told to go somewhere new mid-way, it goes on from the frame it's at.
 * Pure and immutable, the time given to it: the DOM's `mount` and React's `MorphIcon` play it, and
 * so can anything with a clock.
 *
 *   let icon = motion(Menu);
 *   icon = icon.toward(X); // on a press
 *   icon = icon.step(1 / 60); // each frame, until icon.settled
 *   icon.frame(); // what it draws
 */
import { isDrawing } from "./drawing.js";
import { morph, stillOf } from "./morph.js";
/** As near critically damped as makes no overshoot: an icon is nearly there in a third of a second, with no wobble. */
export const PRESS = { stiffness: 260, damping: 32 };
/** What tells two sources apart: the same icon written out twice is the same icon. */
export const keyOf = (source) => (typeof source === "string" ? source : JSON.stringify(source));
/** What of a motion's options shapes its morphs (the spring only moves it), as morph reads them. */
const shapingOf = ({ way = "soft", extra = "auto" }) => JSON.stringify([way, extra]);
/** A stroke this far gone when a motion is turned elsewhere is let go rather than drawn whole again. */
const GONE = 0.5;
class Moving {
    morph;
    t;
    velocity;
    target;
    state;
    constructor(state) {
        this.state = state;
        ({ morph: this.morph, t: this.t, velocity: this.velocity, target: this.target } = state);
    }
    get source() {
        return this.state.sides[this.target];
    }
    get settled() {
        return this.velocity === 0 && this.t === this.target;
    }
    get viewBox() {
        return [...this.morph.viewBox];
    }
    frame() {
        return this.morph.at(this.t);
    }
    toward(next, given) {
        const key = keyOf(next);
        const { keys, sides } = this.state;
        const options = given ?? this.state.options;
        if (key === keys[this.target])
            return given ? new Moving({ ...this.state, options }) : this;
        // Back the way it came (or on again), at the speed it was going: a toggle plays its one morph both ways.
        if (key === keys[1 - this.target]) {
            const target = (1 - this.target);
            // At rest it's on one end, which every way draws exactly as it is: made again with new
            // options, the morph starts from the same frame.
            const again = this.settled && given !== undefined && shapingOf(given) !== shapingOf(this.state.options);
            return new Moving({ ...this.state, ...(again && { morph: morph(sides[0], sides[1], options) }), target, options });
        }
        const here = this.settled ? sides[this.target] : this.here();
        const hereKey = this.settled ? keys[this.target] : keyOf(here);
        return new Moving({ morph: morph(here, next, options), t: 0, velocity: 0, target: 1, sides: [here, next], keys: [hereKey, key], options });
    }
    step(seconds) {
        if (this.settled || !(seconds > 0))
            return this;
        const [away, velocity] = sprung(this.t - this.target, this.velocity, seconds, this.state.options.spring ?? PRESS);
        const t = this.target + away;
        if (Math.abs(away) < 1e-3 && Math.abs(velocity) < 1e-2)
            return this.jump();
        return new Moving({ ...this.state, t, velocity });
    }
    jump() {
        return this.settled ? this : new Moving({ ...this.state, t: this.target, velocity: 0 });
    }
    /** The frame it's at, as a source to morph on from: its parts as they're drawn now. */
    here() {
        const parts = this.frame().filter((part) => part.d);
        if (parts.every((part) => part.fill === undefined))
            return parts.filter((part) => part.width >= GONE).map((part) => part.d);
        const [a, b] = this.state.sides.map((side) => (isDrawing(side) ? side.em : undefined));
        const drawing = {
            parts: parts
                .filter((part) => (part.fill ?? 0) >= GONE || part.width > 0)
                .map((part) => ({
                kind: (part.fill ?? 0) >= GONE ? "fill" : "stroke",
                d: part.d,
                width: part.width,
                ...(part.color !== undefined && { color: part.color }),
                ...(part.opacity !== undefined && { opacity: part.opacity }),
                ...(part.cap && { cap: part.cap }),
                ...(part.join && { join: part.join }),
            })),
            viewBox: this.viewBox,
        };
        // Two words of one size stay words of that size, or the next would be fitted to this frame.
        if (a !== undefined && a === b)
            drawing.em = a;
        return drawing;
    }
}
/**
 * Where a spring is `seconds` on, from `away` from rest moving at `velocity`: its exact path (a
 * unit mass, under, over or critically damped), so a step of any length lands where the spring
 * would, at any frame rate or after a long pause.
 */
export function sprung(away, velocity, seconds, { stiffness, damping }) {
    const w = Math.sqrt(Math.max(0, stiffness));
    if (w === 0) {
        // No pull: the damping alone slows it.
        if (damping <= 0)
            return [away + velocity * seconds, velocity];
        const slowed = Math.exp(-damping * seconds);
        return [away + (velocity * (1 - slowed)) / damping, velocity * slowed];
    }
    const zeta = damping / (2 * w);
    if (Math.abs(zeta - 1) < 1e-6) {
        const fade = Math.exp(-w * seconds);
        const c = velocity + w * away;
        return [(away + c * seconds) * fade, (velocity - w * c * seconds) * fade];
    }
    if (zeta < 1) {
        const a = zeta * w;
        const wd = w * Math.sqrt(1 - zeta * zeta);
        const fade = Math.exp(-a * seconds);
        const cos = Math.cos(wd * seconds);
        const sin = Math.sin(wd * seconds);
        const b = (velocity + a * away) / wd;
        return [fade * (away * cos + b * sin), fade * (velocity * cos - (a * b + away * wd) * sin)];
    }
    const root = w * Math.sqrt(zeta * zeta - 1);
    const r1 = -zeta * w + root;
    const r2 = -zeta * w - root;
    const first = (velocity - r2 * away) / (r1 - r2);
    const second = away - first;
    const e1 = Math.exp(r1 * seconds);
    const e2 = Math.exp(r2 * seconds);
    return [first * e1 + second * e2, r1 * first * e1 + r2 * second * e2];
}
/** A drawing at rest on `source`, ready to be told where to go (`toward`). */
export function motion(source, options = {}) {
    const key = keyOf(source);
    return new Moving({ morph: stillOf(source), t: 1, velocity: 0, target: 1, sides: [source, source], keys: [key, key], options });
}
