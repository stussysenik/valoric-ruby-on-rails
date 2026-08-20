# In-process presence tracker for workspace seat counts.
# Mirrors the room.clients Map in the Node collaboration server.
# ActionCable runs in one process; for multi-process deployment this
# moves to Redis, but the seat-limit contract stays identical.
class WorkspacePresence
  include Singleton

  def initialize
    @rooms = Hash.new { |h, k| h[k] = {} }
    @mutex = Mutex.new
  end

  # Register a user in a workspace. Returns false if at capacity.
  def join(workspace_name, user_id, user_info)
    @mutex.synchronize do
      room = @rooms[workspace_name]
      return false if room.size >= capacity_for(workspace_name)
      return false if room.key?(user_id)
      room[user_id] = user_info
      true
    end
  end

  def leave(workspace_name, user_id)
    @mutex.synchronize do
      @rooms[workspace_name].delete(user_id)
      @rooms.delete(workspace_name) if @rooms[workspace_name].empty?
    end
  end

  def users(workspace_name)
    @mutex.synchronize { @rooms[workspace_name].values }
  end

  def count(workspace_name)
    @mutex.synchronize { @rooms[workspace_name].size }
  end

  private

  def capacity_for(workspace_name)
    ws = Workspace.find_by(name: workspace_name)
    ws&.max_capacity || Workspace::SEAT_CEILING
  end
end
