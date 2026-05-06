# frozen_string_literal: true

# SeedFu doesn't time individual fixtures, so a slow seed file is invisible inside the
# overall db:seed bucket of `[db:migrate timings] seed=…s`. Wrap each run_file call so the
# per-fixture cost is printed as it completes; the existing rollup line keeps the totals.

module FreedomPatches
  module SeedFuTiming
    def run_file(filename)
      seconds = Benchmark.realtime { super }
      relative = Pathname.new(filename).relative_path_from(Rails.root).to_s
      puts "[db:seed] #{relative} (#{seconds.round(2)}s)"
    end

    SeedFu::Runner.prepend(self)
  end
end
