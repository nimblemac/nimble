# Nimble's own free certificate. macOS ties permissions to it, so updates keep them. Losing it means everyone allows Nimble again once.
# It lives in its own locked keychain on the Mac that makes releases. Its password is in that Mac's login keychain. Neither is in this repo.
SIGNING_KEYCHAIN="$HOME/Library/Keychains/nimble-signing.keychain-db"
SIGNING_LIST=()

close_signing() {
  [ -f "$SIGNING_KEYCHAIN" ] || return 0
  [ ${#SIGNING_LIST[@]} -gt 0 ] && security list-keychains -d user -s "${SIGNING_LIST[@]}"
  security lock-keychain "$SIGNING_KEYCHAIN" 2>/dev/null || true
}

# codesign only finds certificates in listed keychains, so list it for a moment and always put the list back.
open_signing() {
  [ -f "$SIGNING_KEYCHAIN" ] || { echo "Nimble's signing certificate isn't on this Mac."; return 1; }
  local line
  while IFS= read -r line; do SIGNING_LIST+=("$line"); done < <(security list-keychains -d user | sed 's/^ *"//; s/"$//')
  [ ${#SIGNING_LIST[@]} -gt 0 ] || { echo "Couldn't read the keychain list."; return 1; }
  security unlock-keychain -p "$(security find-generic-password -a nimble -s nimble-signing -w)" "$SIGNING_KEYCHAIN"
  security list-keychains -d user -s "${SIGNING_LIST[@]}" "$SIGNING_KEYCHAIN"
  IDENTITY=$(security find-identity -p codesigning "$SIGNING_KEYCHAIN" | awk '/\)/ {print $2; exit}')
}
