require "application_system_test_case"

# The upload on the post form is script, and whether an opened upload can run
# script is the browser's decision, so both need a real one.
class UploadsSystemTest < ApplicationSystemTestCase
  include UploadFiles

  setup do
    mock_github(uid: "1001", username: "user-one", avatar_url: "/icon.png")
  end

  test "an author adds an image from the post form and the post shows it" do
    visit new_session_path
    within("main") { click_button "Sign in with GitHub" }
    click_link "Write a post"
    fill_in "Title", with: "How our queue works"
    fill_in "Body", with: "Before."

    attach_file "Add an image", file_with("diagram [v2].gif", "GIF89a")
    assert_selector "[role=status]", text: "Only PNG, WebP and SVG images can be uploaded."
    assert_field "Body", with: "Before."

    attach_file "Add an image", file_with("too-big.png", PNG + "\0" * 2.megabytes)
    assert_selector "[role=status]", text: "The file is larger than 2 MB."

    attach_file "Add an image", Rails.public_path.join("icon.png").to_s
    assert_selector "[role=status]", text: "Image added to the body."
    first = Upload.last
    assert_field "Body", with: "Before.\n![icon](#{first.url})\n"

    # The same input takes a second file, an SVG, at the cursor.
    attach_file "Add an image", file_with("pipeline [v2].svg", SVG)
    assert_field "Body", with: /!\[pipeline v2\]\(\/uploads\/\d{4}\/\h{32}\.svg\)/
    assert_field "Body", with: "Before.\n![icon](#{first.url})\n![pipeline v2](#{Upload.last.url})\n"

    click_button "Save draft"

    assert_selector ".post-status", text: "Draft"
    assert_selector ".post-body img", count: 2
    assert evaluate_script("[...document.querySelectorAll('.post-body img')].every(image => image.complete && image.naturalWidth > 0)")
    take_screenshot
  end

  # The upload check refuses such a file. This one is put on the volume past it, to
  # show what the headers do on their own.
  test "a script in an SVG does not run when the file is opened directly" do
    upload = Upload.store(user: users(:one), file: uploaded_file(SVG))
    upload.file.binwrite(<<~SVG)
      <svg xmlns="http://www.w3.org/2000/svg" onload="this.setAttribute('data-handler', 'ran')">
        <script>document.documentElement.setAttribute('data-script', 'ran')</script>
        <rect width="100" height="100" fill="red"/>
      </svg>
    SVG

    visit upload.url

    assert_selector :xpath, "//*[local-name()='rect']"
    assert_nil evaluate_script("document.documentElement.getAttribute('data-script')")
    assert_nil evaluate_script("document.documentElement.getAttribute('data-handler')")
    assert_equal "null", evaluate_script("window.origin"), "expected a sandboxed document"
  end

  private
    def file_with(name, bytes)
      directory = Pathname(Dir.mktmpdir)
      directory.join(name).tap { |path| path.binwrite(bytes) }.to_s
    end
end
