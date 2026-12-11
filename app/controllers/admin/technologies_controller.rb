# Listing, creating and editing technologies, see docs/technologies.md.
class Admin::TechnologiesController < Admin::BaseController
  before_action :set_technology, only: %i[ edit update ]

  def index
    @technologies = Technology.all.sort_by { |technology| [ technology.name.to_s.downcase, technology.id ] }
    @listed_ids = Technology.listed.ids.to_set
  end

  def new
    @technology = Technology.new
  end

  def create
    @technology = Technology.new(technology_params)
    if @technology.save
      redirect_to edit_admin_technology_path(@technology), notice: "Technology created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @technology.update(technology_params)
      redirect_to edit_admin_technology_path(@technology), notice: "Technology saved.", status: :see_other
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private
    def set_technology
      @technology = Technology.find_by_param!(params[:slug])
    end

    def technology_params
      params.expect(technology: %i[ name description homepage_url github_repo reviewed ])
    end
end
