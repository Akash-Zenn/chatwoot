# Only administrators manage MCP tokens: a token can read whatever its team member can.
class McpTokenPolicy < ApplicationPolicy
  def index?
    @account_user.administrator?
  end

  def tools?
    @account_user.administrator?
  end

  def create?
    @account_user.administrator?
  end

  def update?
    @account_user.administrator?
  end

  def destroy?
    @account_user.administrator?
  end
end
