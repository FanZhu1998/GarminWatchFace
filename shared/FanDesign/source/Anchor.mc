import Toybox.Lang;

module FanDesign {

    // The link between FanFace and Anchor, a planned companion app. The face finds Anchor's
    // complication by these labels, because third-party complications report
    // COMPLICATION_TYPE_INVALID, and launches it with Complications.exitTo. FanFace matches either
    // label.
    //
    // Publisher contract for Anchor (a resource cannot reference this barrel): its /complications
    // entry (id="0") uses longLabel="@Strings.<id>" and shortLabel="@Strings.<id>" whose texts equal
    // LONG_LABEL and LABEL, marked translatable="false"; on start it also calls
    // Complications.updateComplication(0, {:shortLabel => FanDesign.Anchor.LABEL}), and it never
    // uses either label for other text. Garmin suggests five characters for a short label, so check
    // on the watch that LABEL is published intact; the long label is the fallback key.
    //
    // Write these out in full (FanDesign.Anchor.LABEL): under `import FanDesign;` a top-level Anchor
    // symbol in the consuming app shadows this module.
    module Anchor {
        const LONG_LABEL = "Anchor";
        const LABEL = "ANCHOR";
    }
}
