require "test_helper"

class TechnologyLinkTest < ActiveSupport::TestCase
  test "says how one technology relates to another" do
    based = TechnologyLink.create!(from: technologies(:django), to: technologies(:rails), kind: "based_on")
    extending = TechnologyLink.create!(from: technologies(:react), to: technologies(:rails), kind: "extends")

    assert_equal [ "is based on", "extends" ], [ based.verb, extending.verb ]
  end

  test "refuses an unknown kind, a link to itself and a repeat" do
    TechnologyLink.create!(from: technologies(:django), to: technologies(:rails), kind: "based_on")

    assert_not TechnologyLink.new(from: technologies(:django), to: technologies(:rails), kind: "based_on").valid?
    assert_not TechnologyLink.new(from: technologies(:django), to: technologies(:react), kind: "forks").valid?
    assert_not TechnologyLink.new(from: technologies(:rails), to: technologies(:rails), kind: "extends").valid?
  end

  test "goes with either of its technologies" do
    TechnologyLink.create!(from: technologies(:django), to: technologies(:rails), kind: "based_on")
    TechnologyLink.create!(from: technologies(:react), to: technologies(:django), kind: "extends")

    technologies(:django).destroy!

    assert_equal 0, TechnologyLink.count
  end
end
