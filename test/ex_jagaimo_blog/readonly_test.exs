defmodule ExJagaimoBlog.ReadonlyTest do
  # Mutates process-independent global state (:persistent_term), so this
  # can't run concurrently with itself or anything else touching it.
  use ExUnit.Case, async: false

  alias ExJagaimoBlog.Readonly

  setup do
    on_exit(fn -> Readonly.reset!() end)
  end

  describe "enabled?/0" do
    test "defaults to the READONLY_MODE application config" do
      Application.put_env(:ex_jagaimo_blog, :readonly_mode, false)
      refute Readonly.enabled?()

      Readonly.reset!()
      Application.put_env(:ex_jagaimo_blog, :readonly_mode, true)
      assert Readonly.enabled?()

      Application.put_env(:ex_jagaimo_blog, :readonly_mode, false)
    end

    test "enable/0 and disable/0 override the application config" do
      Application.put_env(:ex_jagaimo_blog, :readonly_mode, false)

      Readonly.enable()
      assert Readonly.enabled?()

      Readonly.disable()
      refute Readonly.enabled?()
    end
  end

  describe "enable/0 and disable/0" do
    test "broadcast a change to subscribers" do
      Readonly.subscribe()

      Readonly.enable()
      assert_receive {:readonly_mode_changed, true}

      Readonly.disable()
      assert_receive {:readonly_mode_changed, false}
    end
  end
end
