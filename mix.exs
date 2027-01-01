defmodule Csvtl.MixProject do
  use Mix.Project

  def project do
    [
      app: :csvtl,
      elixirc_paths: if(Mix.env() == :test, do: ["lib", "test/fixtures"], else: ["lib"]),
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:nimble_csv, "~> 1.3"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false}
    ]
  end
end
