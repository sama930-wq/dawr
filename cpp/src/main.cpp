#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <numeric>
#include <queue>
#include <stdexcept>
#include <string>
#include <vector>

struct Ticket {
    int id{};
    int arrival{};
    int duration{};
    int priority{};
};

struct Result {
    int id{};
    int wait{};
    int finish{};
};

int argValue(int argc, char** argv, const std::string& key, int fallback) {
    for (int i = 1; i + 1 < argc; ++i) {
        if (argv[i] == key) return std::stoi(argv[i + 1]);
    }
    return fallback;
}

int main(int argc, char** argv) {
    try {
        const int customers = argValue(argc, argv, "--customers", 200);
        const int counters = argValue(argc, argv, "--counters", 4);
        const int serviceMinutes = argValue(argc, argv, "--service-minutes", 4);
        const int priorityEvery = argValue(argc, argv, "--priority-every", 10);
        if (customers < 1 || counters < 1 || serviceMinutes < 1 || priorityEvery < 0)
            throw std::invalid_argument("All values must be positive (priority-every may be zero).");

        std::vector<Ticket> tickets;
        tickets.reserve(static_cast<std::size_t>(customers));
        for (int i = 0; i < customers; ++i) {
            tickets.push_back({i + 1, i / 5, serviceMinutes + (i % 3), priorityEvery > 0 && i % priorityEvery == 0 ? 1 : 0});
        }

        std::vector<int> counterFree(static_cast<std::size_t>(counters), 0);
        std::vector<Result> results;
        results.reserve(tickets.size());
        std::vector<bool> served(tickets.size(), false);
        int completed = 0;
        int now = 0;

        while (completed < customers) {
            int counter = static_cast<int>(std::min_element(counterFree.begin(), counterFree.end()) - counterFree.begin());
            now = std::max(now, counterFree[static_cast<std::size_t>(counter)]);
            int chosen = -1;
            double bestScore = -1e9;
            for (int i = 0; i < customers; ++i) {
                if (served[static_cast<std::size_t>(i)] || tickets[static_cast<std::size_t>(i)].arrival > now) continue;
                const auto& t = tickets[static_cast<std::size_t>(i)];
                const int waited = now - t.arrival;
                const double score = static_cast<double>(t.priority * 100) + static_cast<double>(waited / 5);
                if (score > bestScore || (score == bestScore && (chosen < 0 || t.arrival < tickets[static_cast<std::size_t>(chosen)].arrival))) {
                    bestScore = score;
                    chosen = i;
                }
            }
            if (chosen < 0) {
                now = tickets[static_cast<std::size_t>(completed)].arrival;
                continue;
            }
            const auto& t = tickets[static_cast<std::size_t>(chosen)];
            const int wait = now - t.arrival;
            const int finish = now + t.duration;
            served[static_cast<std::size_t>(chosen)] = true;
            counterFree[static_cast<std::size_t>(counter)] = finish;
            results.push_back({t.id, wait, finish});
            ++completed;
        }

        std::vector<int> waits;
        waits.reserve(results.size());
        for (const auto& r : results) waits.push_back(r.wait);
        std::sort(waits.begin(), waits.end());
        const double average = std::accumulate(waits.begin(), waits.end(), 0.0) / waits.size();
        const int p95 = waits[static_cast<std::size_t>(std::ceil(0.95 * waits.size()) - 1)];
        std::cout << "Dawr Queue Simulator\n"
                  << "customers=" << customers << " counters=" << counters << "\n"
                  << "average_wait_minutes=" << std::fixed << std::setprecision(2) << average << "\n"
                  << "p95_wait_minutes=" << p95 << "\n"
                  << "completed=" << completed << "\n";
        return completed == customers ? EXIT_SUCCESS : EXIT_FAILURE;
    } catch (const std::exception& ex) {
        std::cerr << "error: " << ex.what() << "\n";
        return EXIT_FAILURE;
    }
}
