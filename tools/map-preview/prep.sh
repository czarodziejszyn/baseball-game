#!/bin/sh
# Makes Lune-runnable copies of the map builder (src/server/MapBuilder) and the shared modules it
# uses, in ./build: Roblox globals come from rt.luau / @lune/roblox, Roblox-style requires become
# path requires.
cd "$(dirname "$0")"
mkdir -p build
HDR='local roblox = require("@lune/roblox")
local RT = require("./rt")
local game, workspace, Random = RT.game, RT.workspace, RT.Random
local Instance, Vector3, Vector2, CFrame, Color3, Enum = roblox.Instance, roblox.Vector3, roblox.Vector2, roblox.CFrame, roblox.Color3, roblox.Enum
local UDim2, UDim, ColorSequence, NumberSequence, NumberRange = roblox.UDim2, roblox.UDim, roblox.ColorSequence, roblox.NumberSequence, roblox.NumberRange
local ColorSequenceKeypoint, NumberSequenceKeypoint = roblox.ColorSequenceKeypoint, roblox.NumberSequenceKeypoint
'
fix() {
  sed -e 's#local Shared = game.ReplicatedStorage.Shared#local Shared = nil#' \
      -e 's#local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")#local Shared = nil#' \
      -e 's#require(Shared\.\([A-Za-z]*\))#require("./\1")#g' \
      -e 's#require(script\.Parent\.\([A-Za-z]*\))#require("./\1")#g' \
      -e 's#require(script\.\([A-Za-z]*\))#require("./\1")#g' \
      -e 's#workspace\.Terrain#RT.terrain#g' "$1"
}
for f in Worlds Pets Format Config; do
  { printf '%s' "$HDR"; fix ../../src/shared/$f.luau; } > build/$f.luau
done
{ printf '%s' "$HDR"; fix ../../src/server/MapBuilder/init.luau; } > build/MapBuilder.luau
for f in Props Themes Dispensers Ground; do
  { printf '%s' "$HDR"; fix ../../src/server/MapBuilder/$f.luau; } > build/$f.luau
done
cp rt.luau dump.luau barriers.luau build/
