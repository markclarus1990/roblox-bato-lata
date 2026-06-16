--!strict
-- TayaSelector.lua
-- Handles selection of the Taya (the player who is "it").
-- Implements multiple selection strategies with server-side validation.

local Players = game:GetService("Players")

export type SelectionStrategy = "Random"

export type TayaSelectorModule = {
	CurrentTayaUserId: number,
	SelectTaya: (playerIds: { number }, strategy: SelectionStrategy) -> (number, string?),
	IsPlayerTaya: (player: Player) -> boolean,
	ClearTaya: () -> (),
}

local TayaSelector: TayaSelectorModule = {
	CurrentTayaUserId = -1,
} :: TayaSelectorModule

function TayaSelector.SelectTaya(playerIds: { number }, strategy: SelectionStrategy): (number, string?)
	if #playerIds == 0 then
		return -1, "No players available to select as Taya"
	end

	if strategy == "Random" then
		local randomIndex: number = math.random(1, #playerIds)
		local selectedId: number = playerIds[randomIndex]

		local player: Player? = Players:GetPlayerByUserId(selectedId)
		if not player then
			return -1, "Selected player is no longer in the game"
		end

		if not player.Parent then
			return -1, "Selected player has left the game"
		end

		TayaSelector.CurrentTayaUserId = selectedId
		return selectedId, nil
	end

	return -1, "Unknown selection strategy"
end

function TayaSelector.IsPlayerTaya(player: Player): boolean
	return player.UserId == TayaSelector.CurrentTayaUserId
end

function TayaSelector.ClearTaya(): ()
	TayaSelector.CurrentTayaUserId = -1
end

return TayaSelector
