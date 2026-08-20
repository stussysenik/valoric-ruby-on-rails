# Health endpoint mirroring the Node collaboration server's /health.
# Reports connected clients, room count, and total capacity.
class HealthController < ApplicationController
  skip_auth_for :show
  def show
    presence = WorkspacePresence.instance
    workspaces = Workspace.all
    total_active = workspaces.sum { |w| presence.count(w.name) }

    render json: {
      ok: true,
      status: "valoric-b2b-rails",
      active_clients: total_active,
      workspaces: workspaces.count,
      capacity: Workspace::SEAT_CEILING,
      rooms: workspaces.map { |w|
        {
          name: w.name,
          active: presence.count(w.name),
          capacity: w.max_capacity,
          sequence: w.operations.maximum(:seq) || 0
        }
      }
    }
  end
end
