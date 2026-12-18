-- wowproof setup for MagicMap's proofs: Blizzard art from the library's pinned
-- sources (Interface\ paths from wow-ui-textures, FileDataIDs such as the
-- minimap tiles from wago.tools' CASC, and Forever-only Interface files such as
-- Gear_64 from CASC by their file ID), the addon's own files (FramesUI's art
-- and fonts) from the checkout, and the client's atlas and file tables: the
-- library's plus MagicMap's own (tests/proof/atlases.lua and files.lua, from
-- .wut/scripts/atlas_catalog.py and file_tables.py; see docs/development.md).
-- Downloads cache in the gitignored .proof-art/.
package.path = "./tests/?.lua;" .. package.path

local Mock = require("wowmock")
local ClientData = require("wowmock.clientdata")
local Proof = require("wowproof")
local MockState = require("wowproof.adapters.mock_state")
local AddonFiles = require("wowproof.sources.addon_files")
local BlizzardArt = require("wowproof.sources.wow_ui_textures")
local ClientFiles = require("wowproof.sources.wago_casc")

local ART_DIR = os.getenv("MM_PROOF_ART") or ".proof-art"
local ART_FETCH = os.getenv("MM_PROOF_ART_FETCH") ~= "0"
local BUILD = dofile("tests/proof/files.lua").build

ClientData.Add("tests/proof/atlases.lua")
ClientData.Add("tests/proof/files.lua")

local function ArtRef()
	local file = assert(io.open(".wut/clientdata/forever.json"))
	local pin = file:read("*a")
	file:close()
	return assert(pin:match('"art"%s*:%s*{[^}]-"ref"%s*:%s*"(%x+)"'), "no art ref in clientdata/forever.json")
end

local Setup = {}

local blizzardArt = BlizzardArt({
	ref = ArtRef(), dir = ART_DIR, fetch = ART_FETCH,
	token = os.getenv("GITHUB_TOKEN") or os.getenv("GH_TOKEN"),
})
local clientFiles = ClientFiles({ build = BUILD, dir = ART_DIR, fetch = ART_FETCH, fileID = ClientData.FileID })

function Setup.Texture(path)
	return AddonFiles.Resolve(path) or blizzardArt(path) or clientFiles(path)
end

function Setup.Proof(options)
	options = options or {}
	return Proof.New({
		adapter = MockState({
			isSecret = Mock.IsSecret,
			reveal = function(value) return value.secretValue end,
			objects = function() return Mock.objects end,
			globals = _G,
		}),
		outDir = options.outDir or os.getenv("MM_PROOF_DIR") or ".proof",
		title = "MagicMap proof",
		assets = { textures = Setup.Texture, atlases = function(name) return select(2, ClientData.Atlas(name)) end },
	})
end

return Setup
