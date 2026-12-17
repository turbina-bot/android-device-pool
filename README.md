# android-device-pool

Android emulators on GitHub Actions KVM runners for manual and agent-driven app testing.
Each job boots one emulator and publishes its adb port through a reverse SSH forward to a relay
host. See `.github/workflows/devices.yml` for the inputs and secrets.
