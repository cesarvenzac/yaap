/**
 * Drawing a frame: each part as a `<path>`'s attributes, or a whole frame as SVG markup. An
 * icon's parts are strokes in the current colour, `strokeWidth` wide at a width of 1, with round
 * ends; a drawing's carry their own paint.
 */
const number = (value) => String(Number(value.toFixed(4)));
/**
 * A part as a `<path>` draws it: its path data and its paint, the fill rule its holes need.
 * Every part of a morph gets the same attributes, frame after frame, so setting them all each
 * frame leaves nothing behind from the last.
 */
export function attributesOf(part, { strokeWidth = 2 } = {}) {
    if (part.fill === undefined) {
        return { d: part.d, fill: "none", stroke: "currentColor", "stroke-width": number(strokeWidth * part.width), "stroke-linecap": "round", "stroke-linejoin": "round" };
    }
    const color = part.color ?? "currentColor";
    return {
        d: part.d,
        fill: part.fill > 0 ? color : "none",
        stroke: part.width > 0 ? color : "none",
        "fill-opacity": number(part.fill),
        "fill-rule": "evenodd",
        "stroke-width": number(part.width),
        "stroke-linecap": part.cap ?? "round",
        "stroke-linejoin": part.join ?? "round",
        opacity: number(part.opacity ?? 1),
    };
}
/** Whether an attribute only says what SVG would assume, or paints what isn't drawn. */
const needless = (name, value, attributes) => ((name === "fill-opacity" || name === "opacity") && value === "1") ||
    (name.startsWith("fill-") && attributes.fill === "none") ||
    (name.startsWith("stroke-") && attributes.stroke === "none");
const escape = (value) => value.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");
/** The frame at `t` as an SVG document: for a server, an `<img>`, a file or a GIF's frames. */
export function svgOf(m, t, { color, width, height, ...paint } = {}) {
    const root = [`xmlns="http://www.w3.org/2000/svg"`, `viewBox="${m.viewBox.map(number).join(" ")}"`];
    if (width !== undefined)
        root.push(`width="${number(width)}"`);
    if (height !== undefined)
        root.push(`height="${number(height)}"`);
    if (color !== undefined)
        root.push(`color="${escape(color)}"`);
    const paths = m
        .at(t)
        .filter((part) => part.d)
        .map((part) => {
        const attributes = attributesOf(part, paint);
        return `<path ${Object.entries(attributes)
            .filter(([name, value]) => value !== undefined && !needless(name, value, attributes))
            .map(([name, value]) => `${name}="${escape(value)}"`)
            .join(" ")}/>`;
    });
    return `<svg ${root.join(" ")}>${paths.join("")}</svg>`;
}
