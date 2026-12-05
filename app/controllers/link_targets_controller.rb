# What a [[ link in a post can name, for the editor's menu.
class LinkTargetsController < ApplicationController
  LIMIT = 10

  def index
    prefix = "#{Topic.sanitize_sql_like(params[:q].to_s.first(200))}%"
    targets = [ Technology, Topic ].flat_map do |model|
      names = model.where("name LIKE ? ESCAPE '\\'", prefix)
        # A name with a bracket cannot be written in a link.
        .where("instr(name, '[') = 0 AND instr(name, ']') = 0")
        .order(Arel.sql("lower(name)")).limit(LIMIT).pluck(:name)
      names.map { |name| { type: model.name.downcase, name: name } }
    end
    render json: targets.sort_by { |target| target[:name].downcase }.first(LIMIT)
  end

  private
    # The editor's script asks, so there is no page to come back to after signing in.
    def request_authentication
      head :unauthorized
    end
end
