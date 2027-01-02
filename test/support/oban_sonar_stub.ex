defmodule ExJagaimoBlog.ObanSonarStub do
  @moduledoc """
  Stands in for `Oban.Sonar`, which Oban doesn't start under
  `testing: :manual` but Oban Web asks for its connection status.
  """
  use GenServer

  def start_link(_opts \\ []) do
    GenServer.start_link(__MODULE__, nil, name: Oban.Registry.via(Oban, Oban.Sonar))
  end

  @impl true
  def init(nil), do: {:ok, nil}

  @impl true
  def handle_call(:get_status, _from, state), do: {:reply, :solitary, state}
  def handle_call(:get_nodes, _from, state), do: {:reply, [], state}
end
