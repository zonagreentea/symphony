# Symphony

Pure native Zsh library for streaming, filtering, and auditing real-time Apple ecosystem device-to-device connections and connected hardware as NDJSON.

## Commands
- **symphony**: Stream real-time Apple connectivity API calls (`symphony 5`, `pre`, `post`, `wrap`).
- **conductor**: Filter live calls using `key=value` criteria (`layer=`, `eco=`, `daemon=`, `api=`, `msg=`, `depth=`, `not=`) and positional seconds (`conductor layer=ipod 10`).
- **ecosystem**: Deduplicated NDJSON inventory of all currently connected hardware and accessories.

## Installation
```zsh
git clone https://github.com ~/symphony
echo "source ~/symphony/symphony.plugin.zsh" >> ~/.zshrc
source ~/.zshrc
```
