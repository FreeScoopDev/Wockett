### Internal
- UI smoke tests tap the first match of an alert button. On iOS 27 a permission alert lists each button twice, one nested in the other, so an exact lookup failed with "Multiple matching elements": 46 of 57 UI tests failed on the first Xcode 27 CI run, all at the Motion & Fitness prompt. Tests only; the app is unchanged.
