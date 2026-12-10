### Added
- The staff dashboard handles reports on races and on racers' entries, and a
  race creator's request to delete a race others have joined. Without it,
  race reports would pile up unseen and the app's promise that "the Wockett
  team removes it" would be false. A reported race shows its title, emoji,
  author, target, dates and entries; removing it also deletes its entries,
  one entry can be removed on its own, and an owner's request counts per day
  as a challenge's does. "Also remove their items" on Suspend now includes
  their races. Until the races release deploys `Race` and `RaceEntry` to the
  Production schema, the dashboard treats them as absent and everything else
  works as before.
