;; SPDX-License-Identifier: Apache-2.0
(ns nqon
  (:require [clojure.string :as str]))

(defn- bare-stop? [c nxt]
  (let [u (int c)]
    (or (<= u 0x20) (= u 0x7f)
        (#{\" \\ \, \= \{ \} \[ \]} c)
        (and (= c \/) (or (= nxt \/) (= nxt \*))))))

(defn parse [s]
  (let [n (count s)
        i (atom 0)]
    (letfn [(skip []
              (while (< @i n)
                (let [c (.charAt s @i)]
                  (cond
                    (#{\space \tab \newline \return} c) (swap! i inc)
                    (and (= c \/) (< (inc @i) n) (= (.charAt s (inc @i)) \/))
                    (do (swap! i + 2)
                        (while (and (< @i n) (not= (.charAt s @i) \newline)) (swap! i inc)))
                    :else (throw (ex-info "break" {:break true}))))))
            (skip-safe [] (try (skip) (catch Exception e (when-not (:break (ex-data e)) (throw e)))))
            (parse-str []
              (swap! i inc)
              (let [sb (StringBuilder.)]
                (while (and (< @i n) (not= (.charAt s @i) \"))
                  (let [c (.charAt s @i)]
                    (swap! i inc)
                    (if (= c \\)
                      (do (.append sb (.charAt s @i)) (swap! i inc))
                      (.append sb c))))
                (swap! i inc)
                (.toString sb)))
            (parse-key []
              (if (= (.charAt s @i) \")
                (parse-str)
                (let [start @i]
                  (while (and (< @i n) (re-matches #"[A-Za-z0-9_-]" (str (.charAt s @i))))
                    (swap! i inc))
                  (subs s start @i))))
            (parse-entries [exp]
              (loop [m {}]
                (skip-safe)
                (cond
                  (and (not exp) (>= @i n)) m
                  (and exp (< @i n) (= (.charAt s @i) \})) (do (swap! i inc) m)
                  :else
                  (let [k (parse-key)]
                    (skip-safe)
                    (let [v (case (.charAt s @i)
                              \= (do (swap! i inc) (parse-val))
                              \{ (do (swap! i inc) (parse-entries true)))]
                      (when (contains? m k) (throw (ex-info "dup" {})))
                      (skip-safe)
                      (when (and (< @i n) (= (.charAt s @i) \,)) (swap! i inc))
                      (recur (assoc m k v)))))))
            (parse-arr []
              (swap! i inc)
              (loop [v []]
                (skip-safe)
                (if (and (< @i n) (= (.charAt s @i) \]))
                  (do (swap! i inc) v)
                  (let [el (parse-val)]
                    (skip-safe)
                    (when (and (< @i n) (= (.charAt s @i) \,)) (swap! i inc))
                    (recur (conj v el))))))
            (parse-val []
              (skip-safe)
              (let [c (.charAt s @i)]
                (cond
                  (= c \") (parse-str)
                  (= c \{) (do (swap! i inc) (parse-entries true))
                  (= c \[) (parse-arr)
                  :else (let [start @i]
                          (while (and (< @i n)
                                      (not (bare-stop? (.charAt s @i) (if (< (inc @i) n) (.charAt s (inc @i)) \u0000))))
                            (swap! i inc))
                          (let [tok (subs s start @i)]
                            (case tok
                              "true" true
                              "false" false
                              "null" nil
                              tok))))))]
      (skip-safe)
      (if (and (< @i n) (= (.charAt s @i) \{))
        (do (swap! i inc) (parse-entries true))
        (parse-entries false)))))

(let [doc (parse (slurp "examples/project-latest.nqon"))]
  (assert (= "demo" (get doc "name")))
  (assert (= ">" (get doc "version")))
  (assert (= true (get doc "private")))
  (assert (= ">" (get-in doc ["packages" "forge"])))
  (println "CLOJURE_BINDINGS_OK"))
