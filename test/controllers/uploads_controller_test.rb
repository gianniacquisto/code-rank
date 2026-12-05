require "test_helper"

class UploadsControllerTest < ActionDispatch::IntegrationTest
  include UploadFiles
  include AdminTestHelpers

  setup do
    @user = users(:one)
  end

  test "a signed-in user uploads an image and gets its address" do
    login_as @user

    assert_difference -> { @user.uploads.count }, 1 do
      post uploads_path, params: { file: uploaded_file(PNG, "My diagram.png") }
    end

    assert_response :created
    assert_equal({ "url" => Upload.last.url }, response.parsed_body)
  end

  test "a refused upload answers with the reason" do
    login_as @user

    assert_no_difference -> { Upload.count } do
      post uploads_path, params: { file: uploaded_file("GIF89a", "diagram.png") }
      assert_response :unprocessable_entity
      assert_equal "Only PNG, WebP and SVG images can be uploaded.", response.parsed_body["error"]

      post uploads_path, params: { file: uploaded_file(PNG + "\0" * 2.megabytes) }
      assert_response :unprocessable_entity
      assert_equal "The file is larger than 2 MB.", response.parsed_body["error"]

      post uploads_path, params: { file: uploaded_file(svg("<script>alert(1)</script>"), "x.svg", "image/svg+xml") }
      assert_response :unprocessable_entity
      assert_match "SVG refused", response.parsed_body["error"]
    end
  end

  test "a request without a file is refused" do
    login_as @user

    [ {}, { file: "../../config/master.key" }, { file: [ "a" ] }, { file: { path: "/etc/passwd" } } ].each do |params|
      post uploads_path, params: params

      assert_response :unprocessable_entity, params.inspect
      assert_equal "Choose a file to upload.", response.parsed_body["error"]
    end
  end

  test "a guest cannot upload" do
    assert_no_difference -> { Upload.count } do
      post uploads_path, params: { file: uploaded_file(PNG) }
    end

    assert_redirected_to new_session_path
  end

  test "an upload needs the form's token" do
    login_as @user
    ActionController::Base.allow_forgery_protection = true

    assert_no_difference -> { Upload.count } do
      post uploads_path, params: { file: uploaded_file(PNG) }
    end
    assert_response :unprocessable_entity
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test "a suspended user cannot upload" do
    login_as @user
    assert @user.suspend(by: create_admin, reason: "spam")

    assert_no_difference -> { Upload.count } do
      post uploads_path, params: { file: uploaded_file(PNG) }
    end
  end

  test "anyone reads an upload, locked down so it can run and load nothing" do
    { PNG => "image/png", WEBP => "image/webp", SVG => "image/svg+xml" }.each do |bytes, type|
      upload = store(bytes)

      get upload.url

      assert_response :success
      assert_equal bytes.b, response.body.b
      assert_equal type, response.media_type
      assert_equal "sandbox; default-src 'none'; style-src 'unsafe-inline'", response.headers["Content-Security-Policy"]
      assert_equal "nosniff", response.headers["X-Content-Type-Options"]
      assert_match(/\Ainline;/, response.headers["Content-Disposition"])
      # Private, so no shared cache (Thruster's included) keeps a file that is later hidden.
      assert_equal [ "max-age=86400", "private" ], response.headers["Cache-Control"].split(", ").sort
    end
  end

  test "the headers hold for a hostile file however it got onto the volume" do
    upload = store(SVG)
    upload.file.binwrite(svg("<script>alert(1)</script>"))

    get upload.url

    assert_equal "sandbox; default-src 'none'; style-src 'unsafe-inline'", response.headers["Content-Security-Policy"]
  end

  test "a suspended owner's uploads are hidden from everyone but admins, and come back" do
    upload = store(PNG)
    admin = create_admin
    assert @user.suspend(by: admin, reason: "spam")

    get upload.url
    assert_response :not_found

    login_as users(:two)
    get upload.url
    assert_response :not_found

    logout
    login_as admin
    get upload.url
    assert_response :success

    logout
    assert @user.unsuspend(by: admin)
    get upload.url
    assert_response :success
  end

  test "removing a post leaves its images" do
    upload = store(PNG)
    record = @user.posts.create!(title: "With a picture", body: "![a](#{upload.url})")
    assert record.publish
    assert record.remove(by: create_admin, reason: "spam")

    get upload.url

    assert_response :success
  end

  test "only a recorded upload is served" do
    upload = store(PNG)
    year = Time.current.year
    stray = Upload.root.join("#{year}/#{"a" * 32}.png")
    stray.binwrite(PNG)

    [
      "/uploads/#{year}/#{"a" * 32}.png",
      "/uploads/#{upload.path.sub(/png\z/, "svg")}",
      "/uploads/#{year}/..%2F..%2Fdevelopment.sqlite3",
      "/uploads/#{upload.path}/extra"
    ].each do |address|
      get address

      assert_response :not_found, address
    end

    upload.file.delete
    get upload.url
    assert_response :not_found, "a row whose file is gone"
  ensure
    stray&.delete
  end

  test "a published post shows its uploaded image" do
    upload = store(SVG)
    record = @user.posts.create!(title: "With a picture", body: "![the pipeline](#{upload.url})")
    assert record.publish

    get post_path(record)

    assert_select ".post-body img[src=?][alt=?]", upload.url, "the pipeline"
  end

  private
    def store(bytes)
      Upload.store(user: @user, file: uploaded_file(bytes)).tap { |upload| assert upload.persisted? }
    end
end
