import java.awt.*;
import java.awt.font.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.io.*;
import java.util.*;
import java.util.List;
import javax.imageio.ImageIO;

/**
 * FontGen - BMFont-compatible bitmap font generator (text .fnt + RGBA .png) for Connect IQ,
 * plus an SVG path exporter for the launcher icon.
 *
 *   FontGen info    <ttf> <sizePx>
 *   FontGen bmfont  <ttf> <sizePx> <chars> <outBase> <tracking> [base,lineHeight] [tab] [s<width>] [face=<name>] [center]
 *   FontGen fnt     <in.fnt> <outBase> [center] [track=<+n|-n>]
 *   FontGen svgpath <ttf> <sizePx> <text> [tracking]
 *
 * Trailing bmfont options (any order): a "base,lineHeight" pair overrides the vertical metrics;
 * the literal "tab" forces tabular figures (every digit 0-9 gets the widest digit's advance,
 * centered) so per-second / per-minute digits do not jitter with a proportional typeface;
 * "s<width>" (e.g. s1.2) faux-bolds glyphs by stroking the outline that many pixels, for a weight
 * between the font's Regular and Bold when no intermediate weight exists; "face=<name>" sets the
 * .fnt face name (default: the TTF's PostScript name), e.g. so an OFL derivative does not carry
 * the source font's Reserved Font Name; "center" applies case-sensitive punctuation (see
 * casePunctuation).
 *
 * fnt mode re-tunes an existing font without its TTF: it rewrites only metadata (yoffset for
 * "center", every xadvance for "track"), copies the atlas next to <outBase> if the name changes, and
 * gives the same result as generating with those options, so committed fonts stay reproducible.
 */
public class FontGen {
    public static void main(String[] a) throws Exception {
        System.setProperty("java.awt.headless", "true");
        switch (a[0]) {
            case "info":    info(a[1], Float.parseFloat(a[2])); break;
            case "bmfont": {
                String metrics = null; boolean tab = false; double stroke = 0; String face = null; boolean center = false;
                for (int i = 6; i < a.length; i++) {
                    if (a[i].equals("tab")) { tab = true; }
                    else if (a[i].equals("center")) { center = true; }
                    else if (a[i].startsWith("face=")) { face = a[i].substring(5); }
                    else if (a[i].contains(",")) { metrics = a[i]; }
                    else if (a[i].startsWith("s")) { stroke = Double.parseDouble(a[i].substring(1)); }
                    else if (!a[i].equals("-")) { throw new IllegalArgumentException("unknown bmfont option: " + a[i]); }
                }
                bmfont(a[1], Float.parseFloat(a[2]), unescape(a[3]), a[4], Integer.parseInt(a[5]), metrics, tab, stroke, face, center);
                break;
            }
            case "fnt": {
                boolean center = false; int track = 0;
                for (int i = 3; i < a.length; i++) {
                    if (a[i].equals("center")) { center = true; }
                    else if (a[i].startsWith("track=")) { track = Integer.parseInt(a[i].substring(6)); }
                    else { throw new IllegalArgumentException("unknown fnt option: " + a[i]); }
                }
                fnt(a[1], a[2], center, track);
                break;
            }
            case "svgpath": svgpath(a[1], Float.parseFloat(a[2]), unescape(a[3]), a.length > 4 ? Float.parseFloat(a[4]) : 0f); break;
            default: throw new IllegalArgumentException("mode");
        }
    }

    /** Expand \\uXXXX escapes so non-ASCII glyphs survive the Windows console. */
    static String unescape(String s) {
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < s.length(); i++) {
            char ch = s.charAt(i);
            if (ch == '\\' && i + 5 < s.length() + 0 && s.charAt(i + 1) == 'u') {
                out.append((char) Integer.parseInt(s.substring(i + 2, i + 6), 16));
                i += 5;
            } else {
                out.append(ch);
            }
        }
        return out.toString();
    }

    static final FontRenderContext FRC = new FontRenderContext(null, RenderingHints.VALUE_TEXT_ANTIALIAS_ON, RenderingHints.VALUE_FRACTIONALMETRICS_ON);

    static Font load(String ttf, float size) throws Exception {
        return Font.createFont(Font.TRUETYPE_FONT, new File(ttf)).deriveFont(size);
    }

    static void info(String ttf, float size) throws Exception {
        Font f = load(ttf, size);
        LineMetrics lm = f.getLineMetrics("0", FRC);
        System.out.printf("%s | family=%s | ps=%s%n", f.getFontName(), f.getFamily(), f.getPSName());
        System.out.printf("size=%.0f ascent=%.1f descent=%.1f leading=%.1f%n", size, lm.getAscent(), lm.getDescent(), lm.getLeading());
        for (String s : new String[]{"0", "1", "8", "H", "x", ":", ","}) {
            GlyphVector gv = f.createGlyphVector(FRC, s);
            Rectangle2D b = gv.getOutline().getBounds2D();
            System.out.printf("  [%s] bounds x=%.1f y=%.1f w=%.1f h=%.1f advance=%.1f%n", s, b.getX(), b.getY(), b.getWidth(), b.getHeight(), gv.getGlyphMetrics(0).getAdvance());
        }
    }

    static class G { int cp; Shape outline; Rectangle box; int adv; int xoffAdj; int x, y; int yoff; int inkTop = -1, inkBot = -1; }

    /** Glyphs whose vertical position "center" corrects. */
    static final String CASE_PUNCT = ":\u00b7";   // colon and middle dot (source stays ASCII)

    /**
     * Case-sensitive punctuation, as OpenType's 'case' feature does for capitals and figures: DIN
     * draws ':' and the middle dot (U+00B7) on the lowercase axis, so beside figures and capitals
     * they sit low. Each is moved so its ink is centered on the figures' ink (union of 0-9; when a
     * font has no figures, capitals without the Q and J tails, which would pull the reference
     * down). Ink rows are glyph-cell rows with coverage >= 50%, measured the same way at
     * generation and on an existing atlas, so both paths agree. A half-pixel tie rounds upward,
     * toward the optical center (figures carry more weight low). Returns the corrected yoffsets;
     * a glyph never moves above the line top.
     */
    static int[] casePunctuation(int[] cp, int[] yoff, int[] inkTop, int[] inkBot) {
        int top = Integer.MAX_VALUE, bot = Integer.MIN_VALUE;
        for (String ref : new String[]{"0123456789", "ABCDEFGHIKLMNOPRSTUVWXYZ"}) {
            for (int i = 0; i < cp.length; i++) {
                if (ref.indexOf(cp[i]) >= 0 && inkTop[i] >= 0) {
                    top = Math.min(top, yoff[i] + inkTop[i]);
                    bot = Math.max(bot, yoff[i] + inkBot[i]);
                }
            }
            if (top != Integer.MAX_VALUE) break;
        }
        int[] out = yoff.clone();
        if (top == Integer.MAX_VALUE) {
            System.err.println("WARN: center found no figure or capital ink; nothing moved");
            return out;
        }
        double mid = (top + bot) / 2.0;
        for (int i = 0; i < cp.length; i++) {
            if (CASE_PUNCT.indexOf(cp[i]) < 0 || inkTop[i] < 0) continue;
            double own = yoff[i] + (inkTop[i] + inkBot[i]) / 2.0;
            out[i] = Math.max(0, yoff[i] - (int) Math.round(own - mid));
        }
        return out;
    }

    /** First and last rows of a glyph cell with coverage >= 50% ({-1, -1} if empty). Coverage is
     *  min(alpha, red), which reads both FontGen atlases (coverage in RGB and A) and white-on-alpha ones. */
    static int[] inkRows(BufferedImage img, int x, int y, int w, int h) {
        int top = -1, bot = -1;
        for (int yy = 0; yy < h; yy++) {
            for (int xx = 0; xx < w; xx++) {
                int argb = img.getRGB(x + xx, y + yy);
                if (Math.min((argb >>> 24) & 0xff, (argb >>> 16) & 0xff) >= 128) {
                    if (top < 0) top = yy;
                    bot = yy;
                    break;
                }
            }
        }
        return new int[]{top, bot};
    }

    static void bmfont(String ttf, float size, String chars, String outBase, int tracking, String metricsOverride, boolean tabular, double stroke, String face, boolean center) throws Exception {
        int sp = (stroke > 0) ? (int) Math.ceil(stroke / 2.0) : 0;   // extra glyph-box padding for the stroke
        Font f = load(ttf, size);
        List<G> gs = new ArrayList<>();
        int minTop = Integer.MAX_VALUE, maxBottom = Integer.MIN_VALUE;
        LinkedHashSet<Integer> cps = new LinkedHashSet<>();
        chars.codePoints().forEach(cps::add);
        for (int cp : cps) {
            if (!f.canDisplay(cp)) { System.err.println("WARN: font lacks U+" + Integer.toHexString(cp)); continue; }
            String s = new String(Character.toChars(cp));
            GlyphVector gv = f.createGlyphVector(FRC, s);
            G g = new G();
            g.cp = cp;
            g.outline = gv.getOutline();
            Rectangle2D b = g.outline.getBounds2D();
            g.adv = Math.round(gv.getGlyphMetrics(0).getAdvance()) + tracking;
            if (b.isEmpty()) {                       // space etc.
                g.box = new Rectangle(0, 0, 1, 1);
                g.outline = null;
            } else {
                int x0 = (int) Math.floor(b.getX()) - 1 - sp, y0 = (int) Math.floor(b.getY()) - 1 - sp;
                int x1 = (int) Math.ceil(b.getMaxX()) + 1 + sp, y1 = (int) Math.ceil(b.getMaxY()) + 1 + sp;
                g.box = new Rectangle(x0, y0, x1 - x0, y1 - y0);
                minTop = Math.min(minTop, y0);
                maxBottom = Math.max(maxBottom, y1);
            }
            gs.add(g);
        }
        int base, lineHeight;
        if (metricsOverride != null) {
            String[] p = metricsOverride.split(",");
            base = Integer.parseInt(p[0]); lineHeight = Integer.parseInt(p[1]);
        } else {
            base = -minTop;                       // tight: line top = tallest glyph top
            lineHeight = base + Math.max(0, maxBottom);
        }

        // Tabular figures: give every digit the widest digit's advance, centered, so changing
        // numbers do not shift horizontally. Letters and punctuation stay proportional.
        if (tabular) {
            int maxDigitAdv = 0;
            for (G g : gs) { if (g.cp >= '0' && g.cp <= '9') { maxDigitAdv = Math.max(maxDigitAdv, g.adv); } }
            for (G g : gs) {
                if (g.cp >= '0' && g.cp <= '9') {
                    g.xoffAdj = (maxDigitAdv - g.adv) / 2;
                    g.adv = maxDigitAdv;
                }
            }
        }

        // shelf pack, tallest first
        List<G> order = new ArrayList<>(gs);
        order.sort((p, q) -> q.box.height - p.box.height);
        int texW = 0, texH = 0;
        int[] sizes = {64, 128, 256, 512, 1024, 2048};
        outer:
        for (int W : sizes) {
            for (int H : sizes) {
                if (H > W * 2) break;
                if (pack(order, W, H)) { texW = W; texH = H; break outer; }
            }
        }
        if (texW == 0) throw new RuntimeException("glyphs do not fit a 2048 texture");
        int used = 0;
        for (G g : order) used = Math.max(used, g.y + g.box.height + 1);
        int H2 = 1; while (H2 < used) H2 <<= 1; texH = Math.max(1, Math.min(texH, H2));

        BufferedImage atlas = new BufferedImage(texW, texH, BufferedImage.TYPE_INT_ARGB);
        for (G g : order) {
            if (g.outline == null) continue;
            BufferedImage cell = new BufferedImage(g.box.width, g.box.height, BufferedImage.TYPE_INT_ARGB);
            Graphics2D gr = cell.createGraphics();
            gr.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
            gr.setRenderingHint(RenderingHints.KEY_RENDERING, RenderingHints.VALUE_RENDER_QUALITY);
            gr.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL, RenderingHints.VALUE_STROKE_PURE);
            gr.setColor(Color.WHITE);
            gr.translate(-g.box.x, -g.box.y);
            gr.fill(g.outline);
            if (stroke > 0) {                        // faux-bold: thicken strokes ~stroke/2 px each side
                gr.setStroke(new BasicStroke((float) stroke, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND));
                gr.draw(g.outline);
            }
            gr.dispose();
            int[] ink = inkRows(cell, 0, 0, g.box.width, g.box.height);
            g.inkTop = ink[0]; g.inkBot = ink[1];
            for (int yy = 0; yy < g.box.height; yy++) for (int xx = 0; xx < g.box.width; xx++) {
                int a = (cell.getRGB(xx, yy) >>> 24) & 0xff;
                atlas.setRGB(g.x + xx, g.y + yy, (a << 24) | (a << 16) | (a << 8) | a);   // coverage in RGB and A
            }
        }
        String png = new File(outBase).getName() + ".png";
        ImageIO.write(atlas, "png", new File(outBase + ".png"));

        for (G g : gs) g.yoff = (g.outline == null) ? 0 : base + g.box.y;
        if (center) {
            int n = gs.size();
            int[] cp = new int[n], yo = new int[n], it = new int[n], ib = new int[n];
            for (int i = 0; i < n; i++) { G g = gs.get(i); cp[i] = g.cp; yo[i] = g.yoff; it[i] = g.inkTop; ib[i] = g.inkBot; }
            int[] c = casePunctuation(cp, yo, it, ib);
            for (int i = 0; i < n; i++) gs.get(i).yoff = c[i];
        }

        StringBuilder sb = new StringBuilder();
        sb.append(String.format("info face=\"%s\" size=%d bold=0 italic=0 charset=\"\" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1 outline=0\n", (face != null) ? face : f.getPSName(), Math.round(size)));
        sb.append(String.format("common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4\n", lineHeight, base, texW, texH));
        sb.append(String.format("page id=0 file=\"%s\"\n", png));
        sb.append(String.format("chars count=%d\n", gs.size()));
        for (G g : gs) {
            int xoff = (g.outline == null) ? 0 : g.box.x + g.xoffAdj;
            sb.append(String.format("char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=0 chnl=15\n",
                g.cp, g.x, g.y, g.box.width, g.box.height, xoff, g.yoff, g.adv));
        }
        sb.append("kernings count=0\n");
        try (Writer w = new OutputStreamWriter(new FileOutputStream(outBase + ".fnt"), "UTF-8")) { w.write(sb.toString()); }
        long pix = 0; for (G g : gs) pix += (long) g.box.width * g.box.height;
        System.out.printf("%s: %d glyphs, texture %dx%d, base=%d lineHeight=%d, glyph px=%d (~%d KB @8bpp)%n",
            new File(outBase).getName(), gs.size(), texW, texH, base, lineHeight, pix, pix / 1024);
    }

    static boolean pack(List<G> order, int W, int H) {
        int x = 1, y = 1, rowH = 0;
        for (G g : order) {
            if (x + g.box.width + 1 > W) { x = 1; y += rowH + 1; rowH = 0; }
            if (y + g.box.height + 1 > H) return false;
            g.x = x; g.y = y;
            x += g.box.width + 1;
            rowH = Math.max(rowH, g.box.height);
        }
        return true;
    }

    /** fnt mode: re-tune an existing BMFont text file instead of regenerating it from the TTF. */
    static void fnt(String inFnt, String outBase, boolean center, int track) throws Exception {
        File in = new File(inFnt);
        List<String> lines = new ArrayList<>(java.nio.file.Files.readAllLines(in.toPath(), java.nio.charset.StandardCharsets.UTF_8));
        String page = null;
        int pages = 0;
        List<Integer> charLines = new ArrayList<>();
        for (int i = 0; i < lines.size(); i++) {
            String l = lines.get(i);
            if (l.startsWith("page ")) {
                pages++;
                java.util.regex.Matcher m = java.util.regex.Pattern.compile("file=\"([^\"]*)\"").matcher(l);
                if (m.find()) page = m.group(1);
            }
            if (l.startsWith("char ")) charLines.add(i);
        }
        if (page == null) throw new IllegalArgumentException("no page file in " + inFnt);
        if (pages != 1) throw new IllegalArgumentException("fnt mode handles single-page fonts only; " + inFnt + " has " + pages + " pages");
        File atlasIn = new File(in.getAbsoluteFile().getParentFile(), page);
        BufferedImage atlas = ImageIO.read(atlasIn);

        int n = charLines.size();
        int[] cp = new int[n], yo = new int[n], it = new int[n], ib = new int[n];
        for (int k = 0; k < n; k++) {
            String l = lines.get(charLines.get(k));
            cp[k] = num(l, "id");
            yo[k] = num(l, "yoffset");
            int[] ink = inkRows(atlas, num(l, "x"), num(l, "y"), num(l, "width"), num(l, "height"));
            it[k] = ink[0]; ib[k] = ink[1];
        }
        int[] yoNew = center ? casePunctuation(cp, yo, it, ib) : yo;

        String outPng = new File(outBase).getName() + ".png";
        for (int k = 0; k < n; k++) {
            int i = charLines.get(k);
            String l = setNum(lines.get(i), "yoffset", yoNew[k]);
            if (track != 0) l = setNum(l, "xadvance", num(l, "xadvance") + track);
            lines.set(i, l);
            if (yoNew[k] != yo[k]) System.out.printf("  U+%04X yoffset %d -> %d%n", cp[k], yo[k], yoNew[k]);
        }
        for (int i = 0; i < lines.size(); i++) {
            if (lines.get(i).startsWith("page ")) lines.set(i, lines.get(i).replaceFirst("file=\"[^\"]*\"", "file=\"" + outPng + "\""));
        }
        File outAtlas = new File(outBase + ".png");
        if (!outAtlas.getCanonicalFile().equals(atlasIn.getCanonicalFile())) {
            java.nio.file.Files.copy(atlasIn.toPath(), outAtlas.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING);
        }
        try (Writer w = new OutputStreamWriter(new FileOutputStream(outBase + ".fnt"), "UTF-8")) {
            for (String l : lines) { w.write(l); w.write("\n"); }
        }
        System.out.printf("%s.fnt: %d glyphs, center=%s, track=%+d%n", new File(outBase).getName(), n, center, track);
    }

    static int num(String line, String key) {
        java.util.regex.Matcher m = java.util.regex.Pattern.compile("\\b" + key + "=(-?\\d+)").matcher(line);
        if (!m.find()) throw new IllegalArgumentException("no " + key + " in: " + line);
        return Integer.parseInt(m.group(1));
    }

    static String setNum(String line, String key, int v) {
        return line.replaceFirst("\\b" + key + "=-?\\d+", key + "=" + v);
    }

    static void svgpath(String ttf, float size, String text, float tracking) throws Exception {
        Font f = load(ttf, size);
        GlyphVector gv = f.createGlyphVector(FRC, text);
        for (int i = 0; i < gv.getNumGlyphs(); i++) {
            Point2D p = gv.getGlyphPosition(i);
            gv.setGlyphPosition(i, new Point2D.Float((float) p.getX() + i * tracking, (float) p.getY()));
        }
        Shape s = gv.getOutline();
        Rectangle2D b = s.getBounds2D();
        StringBuilder d = new StringBuilder();
        PathIterator it = s.getPathIterator(null);
        double[] c = new double[6];
        while (!it.isDone()) {
            int t = it.currentSegment(c);
            switch (t) {
                case PathIterator.SEG_MOVETO:  d.append(String.format(Locale.ROOT, "M%.2f %.2f", c[0], c[1])); break;
                case PathIterator.SEG_LINETO:  d.append(String.format(Locale.ROOT, "L%.2f %.2f", c[0], c[1])); break;
                case PathIterator.SEG_QUADTO:  d.append(String.format(Locale.ROOT, "Q%.2f %.2f %.2f %.2f", c[0], c[1], c[2], c[3])); break;
                case PathIterator.SEG_CUBICTO: d.append(String.format(Locale.ROOT, "C%.2f %.2f %.2f %.2f %.2f %.2f", c[0], c[1], c[2], c[3], c[4], c[5])); break;
                case PathIterator.SEG_CLOSE:   d.append("Z"); break;
            }
            it.next();
        }
        System.out.printf(Locale.ROOT, "BBOX %.2f %.2f %.2f %.2f%n", b.getX(), b.getY(), b.getWidth(), b.getHeight());
        System.out.println("PATH " + d);
    }
}
