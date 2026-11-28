import Toybox.Lang;

module FanDesign {

    // The link between FanFace and its companion watch app (companion/ in this repo). The face finds
    // the app's complication by these labels, because third-party complications report
    // COMPLICATION_TYPE_INVALID, and launches it with Complications.exitTo. FanFace matches either
    // label.
    //
    // Publisher contract for the companion app (a resource cannot reference this barrel): its
    // complications resource has one entry, id="0" with access="private", whose
    // longLabel="@Strings.CompLong" and shortLabel="@Strings.CompShort" have texts equal to
    // LONG_LABEL and LABEL and are marked translatable="false"; on start it also calls
    // Complications.updateComplication(0, {:shortLabel => FanDesign.Companion.LABEL}), and it never
    // uses either label for other text. Private access shows the complication only to apps signed
    // with the same developer key, so build both apps with one key. Garmin suggests five characters
    // for a short label; the long label is the fallback key.
    //
    // The module is named for its role, so renaming the app changes only these two strings, the
    // app's own strings.xml and the README.
    //
    // Write these out in full (FanDesign.Companion.LABEL): under `import FanDesign;` a top-level
    // Companion symbol in the consuming app shadows this module.
    module Companion {
        const LONG_LABEL = "Kern";
        const LABEL = "KERN";
    }
}
