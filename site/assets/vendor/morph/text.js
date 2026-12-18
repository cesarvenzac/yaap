/**
 * Words as drawings, set in a font: each glyph a filled part, the canvas the line's own (its
 * advance, ascender to descender, the baseline at 0), and its size as `em`, so two words set at
 * one size are morphed as they're set rather than fitted to each other. The font is one
 * opentype.js has read, or anything shaped like it: the package reads no font files itself.
 */
/** A line as the font shapes it: its glyphs' outlines and how far it advances. */
function shaped(font, value, size) {
    const paths = font.getPaths ? font.getPaths(value, 0, 0, size) : [font.getPath(value, 0, 0, size)];
    return { paths, width: font.getAdvanceWidth(value, size) };
}
/** The kerning between two glyphs, in font units: none where the font has none to say (opentype.js throws on a font without a kerning table). */
function kerning(font, left, right) {
    try {
        return font.getKerningValue?.(left, right) || 0;
    }
    catch {
        return 0;
    }
}
/** A line set glyph by glyph, each after the one before with their kerning: no ligatures, but no shaping to fail. */
function glyphByGlyph(font, value, size) {
    const k = size / font.unitsPerEm;
    const paths = [];
    let x = 0;
    let previous = null;
    for (const char of value) {
        const glyph = font.charToGlyph(char);
        if (previous)
            x += kerning(font, previous, glyph) * k;
        paths.push(glyph.getPath(x, 0, size));
        x += (glyph.advanceWidth ?? 0) * k;
        previous = glyph;
    }
    return { paths, width: x };
}
/**
 * A word, or a line, set in `font` as a drawing to morph: `morph(text(font, "Hello"),
 * text(font, "World"))`. Its glyphs are filled parts, their holes found as SVG fills them. Set as
 * the font shapes it, or glyph by glyph where its shaping throws.
 */
export function text(font, value, { size = 24, color } = {}) {
    let line;
    try {
        line = shaped(font, value, size);
    }
    catch (error) {
        if (!font.charToGlyph)
            throw error;
        line = glyphByGlyph(font, value, size);
    }
    const parts = [];
    for (const path of line.paths) {
        const d = path.toPathData(3);
        if (!/[0-9]/.test(d))
            continue;
        const part = { kind: "fill", d, rule: "nonzero" };
        if (color !== undefined)
            part.color = color;
        parts.push(part);
    }
    const k = size / font.unitsPerEm;
    const { width } = line;
    return { parts, viewBox: [0, -font.ascender * k, width > 0 ? width : size, (font.ascender - font.descender) * k || size], em: size };
}
