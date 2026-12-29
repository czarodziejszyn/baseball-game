#!/bin/sh
# Makes Lune-runnable copies of src/shared/Pets.luau and PetModels.luau in this folder:
# Roblox globals come from @lune/roblox, script.Parent requires become path requires,
# and Model:GetBoundingBox (not available in Lune) is stubbed.
cd "$(dirname "$0")"
SRC=../../src/shared
HDR='local roblox = require("@lune/roblox")
local Instance, Vector3, Vector2, CFrame, Color3, Enum = roblox.Instance, roblox.Vector3, roblox.Vector2, roblox.CFrame, roblox.Color3, roblox.Enum
local ColorSequence, NumberSequence, NumberRange, NumberSequenceKeypoint, ColorSequenceKeypoint, UDim2 = roblox.ColorSequence, roblox.NumberSequence, roblox.NumberRange, roblox.NumberSequenceKeypoint, roblox.ColorSequenceKeypoint, roblox.UDim2
'
{ printf '%s' "$HDR"; cat $SRC/Pets.luau; } > Pets.luau
{ printf '%s' "$HDR"; sed -e 's#require(script.Parent.Pets)#require("./Pets")#' \
   -e 's#local _, size = b.model:GetBoundingBox()#local size = Vector3.new(0, 3, 0) -- (stub for the test harness)#' $SRC/PetModels.luau; } > PetModels.luau
