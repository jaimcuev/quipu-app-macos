# Accessibility review

On November 21, 2026, an Xcode accessibility audit was run on the macOS first-recording sheet using simulated capture and isolated session storage. The audit reported missing descriptions for the title and participant fields; explicit accessibility labels were added and the targeted description audit now passes for enabled controls.

The initial full audit also reported contrast issues in the disabled window behind the modal, parent/child hierarchy issues, missing descriptions on container elements, and missing accessibility actions on several pop-up controls. These results have not been individually validated with VoiceOver or measured against the active appearance, and should not be treated as resolved or automatically dismissed as framework issues.

The automated UI test runs the description audit for enabled controls and excludes disabled elements and non-interactive group/outline containers; it does not assert contrast, action support, or hierarchy. Follow up on a real interactive Mac with VoiceOver and keyboard navigation, check the active sheet and background separately in light, dark and increased-contrast appearances, and inspect the reported pop-up actions. Test larger text and a small display as well. Do not claim complete accessibility conformance from the automated test alone.
