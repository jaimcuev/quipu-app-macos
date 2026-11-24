# CloudKit sharing experiment

This is a standalone development probe, not an integrated Quipu feature. It uses only a synthetic record and does not open or sync the Quipu library. It tests CloudKit sharing, write access, and a stale write; it does not implement an offline queue, a conflict resolution UI, private invitations, or production synchronization.

**The probe creates an anyone-with-the-link read/write share. Never use real names, emails, meeting information, or production data.** The final app must use restricted invitations and the system sharing UI. Use a dedicated development CloudKit container and remove the zone after the experiment.

## Setup

1. In Xcode, create a separate macOS command-line target or development app containing `Probe.swift`. Set its bundle identifier and signing team to a development App ID that has the iCloud capability with CloudKit enabled, and select a dedicated development CloudKit container. Sign it with a provisioning profile authorizing that capability and container. Use the same app identity and container on both Macs. `swiftc` alone can compile the probe but does not produce a provisioned CloudKit client.
2. Use two Macs signed in with different iCloud accounts that can access the development environment. Run the development-signed executable on both. Set `QUIPU_PROBE_CONTAINER` to the chosen container ID if it differs from `iCloud.com.morph.Quipu`. For sharing tests, use a fresh zone created by `create` below. Depending on container configuration, CloudKit may require the record type and fields to be created in the development schema. Do not deploy this probe schema to production.
3. On the first Mac, run `probe create`. Copy the resulting URL and zone name. The URL grants access to the synthetic data, so send it only to the second tester.
4. On the second Mac, run `probe accept '<url>'`, then `probe read '<url>'` and `probe write '<url>' 'Role from second Mac'`. Run `probe read '<url>'` again to check the write. The owner can run `probe owner-read '<zone name>'` to inspect it from the owner's account.
5. On the second Mac, run `probe conflict '<url>'`. It reads the same record twice, saves one copy, and attempts to save the stale copy. Confirm CloudKit reports a conflict and retains the first update. This probes CloudKit's conditional write, not Quipu's future merge logic.
6. Disable networking on the second Mac and attempt `probe write '<url>' 'Offline change'`. Record the error, then reconnect and run the write again. This command has no local queue: an offline failure is expected and demonstrates why the production app needs one.
7. On the owner Mac, run `probe delete-zone '<zone name>'` to remove the test data and share. Verify it is no longer accessible on the second Mac.

Record the account availability, invitation and read/write results, the error and recovery when offline, the conflict result, and any signing or schema errors. A production prototype must separately test restricted invitations, revocation, automatic retry, simultaneous offline edits, and changes made by the owner and participants across multiple records.
