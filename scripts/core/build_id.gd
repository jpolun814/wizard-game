class_name BuildId
extends RefCounted

## The build this game is. The release workflow (.github/workflows/ci.yml) writes the commit's short
## hash into ID before it exports, so a bug report says which build it came from. "dev" is what the
## editor and a plain checkout show.
const ID := "dev"
