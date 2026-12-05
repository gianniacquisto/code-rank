# Takes an image from the post form and serves it back from storage/uploads.
class UploadsController < ApplicationController
  # An upload opened directly is a document of this site. This keeps even a hostile
  # one from running script or loading anything; an SVG may still style itself.
  POLICY = "sandbox; default-src 'none'; style-src 'unsafe-inline'"

  allow_unauthenticated_access only: :show

  def create
    upload = Upload.store(user: Current.user, file: params[:file])
    if upload.persisted?
      render json: { url: upload.url }, status: :created
    else
      render json: { error: upload.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end

  def show
    # The address comes from the row, so a request cannot name any other file.
    upload = Upload.find_by!(path: "#{params[:year]}/#{params[:name]}")
    authenticated?
    raise ActiveRecord::RecordNotFound unless upload.visible_to?(Current.user) && upload.file.file?

    response.headers["Content-Security-Policy"] = POLICY
    response.headers["X-Content-Type-Options"] = "nosniff"
    # Private: no shared cache keeps serving a file after it is hidden. A browser that has it may, for a day.
    expires_in 1.day
    send_file upload.file, type: upload.content_type, disposition: "inline"
  end
end
