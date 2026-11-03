defmodule AgolWeb.PageController do
  use AgolWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
