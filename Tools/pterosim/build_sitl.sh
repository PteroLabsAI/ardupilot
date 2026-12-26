#!/usr/bin/env bash
# Builds the SITL programs PteroSim starts for its Manual control source (ArduCopter, ArduCopter heli, ArduPlane) into one folder:
#   Linux: statically linked, so they run whatever the glibc;
#   Cygwin: with the cyg*.dll they load, so they run on Windows without Cygwin.
# Host setup: on Linux, Tools/environment_install/install-prereqs-ubuntu.sh; under Cygwin, the packages and pip modules
# .github/workflows/cygwin_build.yml installs.
#
# usage: Tools/pterosim/build_sitl.sh <out dir> [jobs]
set -euo pipefail

out=$(realpath -m "$1")
jobs=${2:-$(nproc)}
cd "$(dirname "$0")/../.."

case "$(uname -s)" in
    Linux) configure=(--static); exe="" ;;
    CYGWIN*) configure=(--toolchain x86_64-pc-cygwin); exe=".exe" ;;
    *) echo "build_sitl.sh: no SITL build for $(uname -s)" >&2; exit 1 ;;
esac

# ArduCopter holds its motors for 2 s after it arms, for the people at a real one's propellers (ArduCopter/config.h:44).
CXXFLAGS="${CXXFLAGS:-} -DARMING_DELAY_SEC=0.0f" python3 ./waf configure --board sitl "${configure[@]}"
# One waf run per vehicle: in one run the plane step relinks arducopter-heli against ArduCopter libraries rebuilt as a multicopter.
for vehicle in copter heli plane; do python3 ./waf "$vehicle" -j"$jobs"; done

mkdir -p "$out"
for program in arducopter arducopter-heli arduplane; do
    cp "build/sitl/bin/$program" "$out/$program$exe"
done
if [ -n "$exe" ]; then
    for program in "$out"/*.exe; do
        cygcheck "$program" | grep -oP 'cyg[^\s\\/]+\.dll' | sort -u | while read -r dll; do cp "/usr/bin/$dll" "$out/"; done
    done
    # The Cygwin package each DLL came from, with its version: the source their licences offer is that version's.
    for dll in "$out"/cyg*.dll; do
        name=$(basename "$dll")
        package=$(cygcheck -f "/usr/bin/$name")
        [ -n "$package" ] || { echo "build_sitl.sh: no Cygwin package owns /usr/bin/$name" >&2; exit 1; }  # cygcheck says nothing and returns 0
        echo "$name $package"
    done > "$out/cygwin_packages.txt"
fi
git rev-parse HEAD > "$out/ardupilot_commit.txt"
