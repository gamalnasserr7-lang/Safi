// Function3: (progress: Float, etaInSeconds: Long, line: String).
                YoutubeDL.getInstance().execute(request, jobId) { progress, etaInSeconds, _ ->
                    emit(
                        mapOf(
                            "jobId" to jobId,
                            "status" to "downloading",
                            "percent" to progress.toDouble(),
                            "eta" to etaInSeconds,
                        )
                    )
                }
                emit(mapOf("jobId" to jobId, "status" to "done", "percent" to 100.0))
            } catch (error: Throwable) {
                emit(
                    mapOf(
                        "jobId" to jobId,
                        "status" to "error",
                        "message" to (error.message ?: "فشل التنزيل."),
                    )
                )
            }
        }
    }

    private fun cancel(jobId: String?, result: MethodChannel.Result) {
        if (jobId.isNullOrBlank()) {
            result.error("BAD_JOB", "رقم العملية فاضي.", null)
            return
        }
        try {
            YoutubeDL.getInstance().destroyProcessById(jobId)
            result.success(null)
        } catch (error: Throwable) {
            result.error("CANCEL_FAILED", error.message, null)
        }
    }

    private fun emit(payload: Map<String, Any?>) {
        mainHandler.post { events?.success(payload) }
    }
}
