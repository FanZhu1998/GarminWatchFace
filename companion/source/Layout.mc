import Toybox.Lang;

// Every coordinate is a fraction of the screen size, so the 42 mm (390), 47 mm (416) and 51 mm
// (454) epix Pro draw proportionally identical screens. Stroke weights and mark sizes are fixed
// pixels, because the three displays share one pixel density (~325 ppi); each says why.
//
// Two circles organize every screen. The breath ring moves between rRest and rFull around the
// center, where the words sit. The outer time circle (rTime) carries the time-left arc and Sit's
// minute dots, so the outer ring always means time, as FanFace's weekly ring does.
class Layout {
    public var w as Number;
    public var h as Number;
    public var cx as Number;
    public var cy as Number;

    public var rRest as Number;          // breath ring at the end of a breath out
    public var rFull as Number;          // breath ring at the end of a 4 s breath in
    public var ringPen as Number;        // breath ring stroke

    public var rTime as Number;          // outer time circle: time-left arc, Sit's track and dots
    public var timePen as Number;        // stroke of the arc and the track
    public var dotR as Number;           // Sit minute dot
    public var dotStep as Number;        // degrees between minute dots: 60 to a lap

    public var hintR as Number;          // START mark on the resume card and after Brief
    public var hintPen as Number;
    public var hintFrom as Number;       // degrees clockwise from 12 o'clock
    public var hintTo as Number;

    public var yWord as Number;          // IN / OUT (HeadFont), centered in the ring
    public var yBig as Number;           // Note's word, or a card's name alone (WordFont)
    public var yName as Number;          // card: the mode name or RESUME (WordFont)
    public var yLine as Number;          // card: the line under it (LabelFont)
    public var yCap1 as Number;          // Sit caption on two lines (LabelFont)
    public var yCap2 as Number;
    public var yCap as Number;           // Sit caption on one line
    public var capW as Number;           // a caption wider than this splits onto two lines
    public var capMax as Number;         // a longer caption line is cut: it stays clear of the dots

    function initialize(width as Number, height as Number) {
        w = width;
        h = height;
        cx = w / 2;
        cy = h / 2;

        rRest = frac(w, 0.24);
        rFull = frac(w, 0.34);           // a small excursion: 41 px on the 47 mm
        ringPen = 2;                     // the ring's fixed weight on every size

        rTime = cx - 6;                  // a dot (r 3) on it ends 3 px inside the edge
        timePen = 3;                     // FanFace's ring and rule weight
        dotR = 3;                        // FanFace's bead: twice the stroke
        dotStep = 6;

        hintR = cx - 4;                  // FanFace's ring radius and weight
        hintPen = 3;
        hintFrom = 50;                   // START sits at 2 o'clock on all three sizes
        hintTo = 70;

        // WordFont's line box includes the tail of Q, so VCENTER sets its capitals 3 px high.
        var wordDy = 3;
        yWord = cy;
        yBig = cy + wordDy;
        yName = frac(h, 0.447) + wordDy; // the name and its line are one stack, centered on cy
        yLine = frac(h, 0.579);
        yCap1 = frac(h, 0.465);
        yCap2 = frac(h, 0.535);
        yCap = cy + 1;                   // LabelFont capitals sit 1 px above its VCENTER line
        capW = frac(w, 0.62);
        capMax = frac(w, 0.84);          // the start line's 328 px at 390: about 20 px inside the dots
    }

    private function frac(base as Number, k as Float) as Number {
        return (base * k + 0.5).toNumber();
    }

    // Breath ring radius at eased position e (0 rest, 1 full) for a pattern's amplitude scale.
    function ringR(e as Float, amp as Float) as Number {
        return (rRest + (rFull - rRest) * amp * e + 0.5).toNumber();
    }

    // A shorter breath in draws a smaller ring, so the ring moves at one speed in every pattern:
    // the full excursion belongs to a 4 s breath in.
    static function ringAmp(inMs as Number) as Float {
        var a = inMs / 4000.0;
        return (a > 1.0) ? 1.0 : a.toFloat();
    }
}
