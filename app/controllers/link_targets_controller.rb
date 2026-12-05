# What a [[ link in a post can name, for the editor's menu.
class LinkTargetsController < ApplicationController
  LIMIT = 10

  def index
    prefix = "#{Topic.sanitize_sql_like(params[:q].to_s.first(200))}%"
    targets = [ Technology.visible_to(Current.user), Topic.all ].flat_map do |scope|
      names = scope.where("name LIKE ? ESCAPE '\\'", prefix)
        # A name with a bracket cannot be written in a link.
        .where("instr(name, '[') = 0 AND instr(name, ']') = 0")
        .order(Arel.sql("lower(name)")).limit(LIMIT).pluck(:name)
      names.map { |name| { type: scope.model_name.element, name: name } }
    end
    render json: targets.sort_by { |target| target[:name].downcase }.first(LIMIT)
  end

  private
    # The editor's script asks, so there is no page to come back to after signing in.
    def request_authentication
      head :unauthorized
    end
end
