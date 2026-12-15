#!/usr/bin/env bash
set -euo pipefail

upstream_url="https://installer.rootapp.com/installer/Linux/X64/Root.AppImage"
manifest_url="https://installer.rootapp.com/installer/Linux/X64/releases.linux.json"

mirror_repo="${MIRROR_REPO:-${GITHUB_REPOSITORY:-Matko802/rootapp-flake}}"
mirror_tag="${MIRROR_TAG:-mirror}"
mirror_base="https://github.com/${mirror_repo}/releases/download/${mirror_tag}/"
token="${GH_TOKEN:-${GITHUB_TOKEN:-}}"

usage() {
  echo "usage: $0 [--check] [--no-mirror] [--repo-root DIR]" >&2
  exit 2
}

check=0
mirror=1
root="${ROOTAPP_REPO_ROOT:-$PWD}"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --check) check=1; shift ;;
    --no-mirror) mirror=0; shift ;;
    --repo-root)
      [ "$#" -ge 2 ] || usage
      root="$2"
      shift 2
      ;;
    *) usage ;;
  esac
done

[ -f "${root}/sources.nix" ] || {
  echo "no sources.nix in ${root}; run from the repo or pass --repo-root" >&2
  exit 1
}

cd "${root}"

current_version="$(sed -n 's/^  version = "\(.*\)";$/\1/p' sources.nix)"
current_url="$(sed -n 's/^  url = "\(.*\)";$/\1/p' sources.nix)"
current_hash="$(sed -n 's/^  hash = "\(.*\)";$/\1/p' sources.nix)"

manifest="$(curl -fsSL -H 'Accept: application/json' "${manifest_url}")"
version="$(python3 -c '
import json, re, sys

data = json.load(sys.stdin)
assets = [
    asset
    for asset in data.get("Assets", [])
    if asset.get("PackageId") == "Root" and asset.get("Type") == "Full"
]
if not assets:
    raise SystemExit("no full Root assets in the release manifest")

def key(asset):
    return tuple(int(part) for part in re.split(r"[^0-9]+", asset["Version"]) if part)

print(max(assets, key=key)["Version"])
' <<<"${manifest}")"

needs_update=0
if [ "${version}" != "${current_version}" ]; then
  needs_update=1
elif [ -z "${current_url}" ] || { [ "${current_url}" != "${upstream_url}" ] && [[ "${current_url}" != "${mirror_base}"* ]]; }; then
  needs_update=1
elif [ "${mirror}" -eq 1 ] && [ -n "${token}" ] && [[ "${current_url}" != "${mirror_base}"* ]]; then
  needs_update=1
fi

if [ "${needs_update}" -eq 0 ]; then
  echo "sources.nix is already at ${version} (${current_hash})"
  exit 0
fi

if [ "${check}" -eq 1 ]; then
  echo "sources.nix is stale: ${current_version} (${current_hash}) -> ${version}" >&2
  exit 1
fi

tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT

file="${tmpdir}/Root-${version}.AppImage"

echo "downloading ${upstream_url}" >&2
curl -fL --retry 3 --retry-delay 2 -o "${file}" "${upstream_url}"

hex="$(sha256sum "${file}" | cut -d' ' -f1)"
hash="sha256:${hex}"

file_version="$(7z x -so "${file}" Root.desktop 2>/dev/null | sed -n 's/^X-AppImage-Version=//p' | head -n 1)"
if [ -z "${file_version}" ]; then
  echo "failed to read X-AppImage-Version from the downloaded AppImage" >&2
  exit 1
fi
if [ "${file_version}" != "${version}" ]; then
  echo "release manifest reports ${version}, AppImage contains ${file_version}" >&2
  version="${file_version}"
fi

url="${upstream_url}"
mirror_name=""

if [ "${mirror}" -eq 1 ] && [ -n "${token}" ]; then
  mirror_name="Root-${version}-${hex:0:12}.AppImage"
  url="${mirror_base}${mirror_name}"
fi

release_id=""
asset_digest=""

fetch_mirror_release() {
  release_id=""
  asset_digest=""
  local response
  if response="$(curl -fsSL \
    -H "Authorization: Bearer ${token}" \
    -H 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/${mirror_repo}/releases/tags/${mirror_tag}" 2>/dev/null)"; then
    read -r release_id asset_digest <<<"$(
      python3 -c '
import json, sys

release = json.load(sys.stdin)
asset = next(
    (asset for asset in release.get("assets", []) if asset.get("name") == sys.argv[1]),
    None,
)
print(release.get("id", ""), (asset or {}).get("digest") or "")
' "${mirror_name}" <<<"${response}"
    )"
  fi
}

if [ -n "${mirror_name}" ]; then
  fetch_mirror_release

  if [ -n "${asset_digest}" ] && [ "${asset_digest}" != "${hash}" ]; then
    echo "mirror asset ${mirror_name} exists with digest ${asset_digest}, expected ${hash}" >&2
    exit 1
  fi

  if [ -z "${asset_digest}" ]; then
    if [ -z "${release_id}" ]; then
      payload="$(python3 -c '
import json, sys

print(json.dumps({
    "tag_name": sys.argv[1],
    "name": "AppImage mirrors",
    "body": "Immutable mirrors of the upstream Root AppImage.",
}))
' "${mirror_tag}")"
      release_id="$(curl -fsSL -X POST \
        -H "Authorization: Bearer ${token}" \
        -H 'Accept: application/vnd.github+json' \
        -H 'Content-Type: application/json' \
        -d "${payload}" \
        "https://api.github.com/repos/${mirror_repo}/releases" \
        | python3 -c 'import json, sys; print(json.load(sys.stdin)["id"])')"
    fi

    echo "uploading ${mirror_name} to ${mirror_repo}@${mirror_tag}" >&2
    if ! curl -fsSL -X POST \
      -H "Authorization: Bearer ${token}" \
      -H 'Accept: application/vnd.github+json' \
      -H 'Content-Type: application/octet-stream' \
      --upload-file "${file}" \
      "https://uploads.github.com/repos/${mirror_repo}/releases/${release_id}/assets?name=${mirror_name}" >/dev/null; then
      echo "upload failed; checking whether the asset already exists" >&2
    fi

    for _ in $(seq 1 60); do
      fetch_mirror_release
      [ "${asset_digest}" = "${hash}" ] && break
      sleep 5
    done

    if [ "${asset_digest}" != "${hash}" ]; then
      echo "mirror asset ${mirror_name} is not available with digest ${hash}" >&2
      exit 1
    fi
  fi
fi

cat > sources.nix <<EOF
{
  version = "${version}";
  url = "${url}";
  hash = "${hash}";
}
EOF

echo "updated sources.nix to ${version} (${hash})"
