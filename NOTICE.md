# Notices / source references

PairDeck 0.1.0, 2026-12-30. Copyright © 2026 PairDeck contributors.
Modified, unofficial distribution under GNU AGPL v3. See LICENSE.
The additional Swift files, icon generator, tests, patch and build tooling are available in this repository at the revision visible in the Actions run.

PairDeck.patch contains excerpts of and changes to [LiveContainer](https://github.com/LiveContainer/LiveContainer/tree/527ea7ec64b4a2ac9de4016cc7d20969a32e81f1) (GNU AGPL v3). Changes: launch sequencing and completion handling, window arrangement, app-list actions, manual refresh bridge, host refresh response handling and display name. The build also adds a separate icon set via tools/stage.py; it leaves the main identifier and signing implementation as supplied by the upstream project. All original authors retain their rights. Refer to the upstream copyright notices, submodules and licenses in the linked source tree.

The combined build uses the upstream [LiveContainer/SideStore](https://github.com/LiveContainer/SideStore/tree/41ced8cb3cad5d4499017b536a99a86bd9a80a9b) release asset 963596548 via LiveContainer's combined packaging flow. This is a development snapshot, derived from [SideStore](https://github.com/SideStore/SideStore) and [AltStore](https://github.com/altstoreio/AltStore); credit to those projects and their contributors. The SideStore application sources and their build configuration are at that exact revision. PairDeck changes the host bridge, not the upstream SideStore authentication implementation.

The upstream packaging tools [dylibify 1.0](https://github.com/LiveContainer/dylibify/tree/5daf713df9fb07724510490c88aa8e00061be14a) (MIT, © 2022 Jake James) and [ldid](https://github.com/ProcursusTeam/ldid/releases/tag/v2.1.5-procursus8) are used only on the build host. Dependency identifiers/digests are in tools/stage.py. No built IPA, certificates, or user data are checked into this repository.
