import Toybox.Lang;

module FanDesign {

    // Dark-theme tokens from fan-zhu.com (assets/css/style.css :root), shared by every app that
    // uses this barrel. Monkey C colors are 0xRRGGBB with no alpha, so the rgba tokens are
    // pre-composited onto --page (#080e18): out = a*fg + (1-a)*bg per channel.
    //
    // Everything but the verdicts is one steel-blue hue. Progress climbs three of its steps, the
    // site's rest -> default -> hover ladder: LINE (a track at rest), ACCENT (data, progress),
    // ACCENT_HI (complete, pressed). BULL and BEAR are verdicts only, never chrome. The notes below
    // give each token's role; each app maps roles to its own elements.
    module Theme {
        const PAGE       = 0x080e18;   // --page          canvas
        const AOD_BG     = 0x000000;   // pure black: always-on and dimmed canvases (AMOLED pixel budget)
        const SURFACE    = 0x0d1523;   // --surface       reserved: raised fill, if cells should read as cards
        const INK        = 0xe8eef7;   // --ink           primary text (the hero numerals)
        const INK_2      = 0xa7b8ce;   // --ink-2         reserved: secondary prose
        const MUTED      = 0x7f92a9;   // --muted         labels, separators, captions; a verdict that recedes
        const ACCENT     = 0x7dabdd;   // --accent        data and progress; a neutral verdict
        const ACCENT_HI  = 0xa7c8ee;   // --accent-hi     complete or pressed (the site's hover color)
        const ACCENT_2   = 0x628ab8;   // --accent-2      the receded tone: secondary numerals, dimmed states
        const ACCENT_DIM = 0x182434;   // --accent-dim    over --page: tinted halo behind an ACCENT mark
        const BULL       = 0x46bf94;   // --bull          positive verdict
        const BEAR       = 0xe5776c;   // --bear          negative verdict
        const LINE       = 0x1e242e;   // --line   over --page: a track at rest (kept faint by design)
        const LINE_2     = 0x2c323c;   // --line-2 over --page: reserved
        const GRID       = 0x3f4b5a;   // structural rules: brighter steel than LINE so sections read
                                       // at arm's length, still calm on the navy (no site token)
    }
}
