import { normalizeVector } from './validators.js';

/**
 * Computes cosine similarity in [-1, 1] between two unit-normalized vectors.
 */
export function cosineSimilarity(vecA, vecB) {
  if (!Array.isArray(vecA) || !Array.isArray(vecB) || vecA.length !== vecB.length) {
    return -1;
  }
  let dot = 0;
  let normA = 0;
  let normB = 0;
  for (let i = 0; i < vecA.length; i++) {
    dot += vecA[i] * vecB[i];
    normA += vecA[i] * vecA[i];
    normB += vecB[i] * vecB[i];
  }
  const denom = Math.sqrt(normA) * Math.sqrt(normB);
  if (denom === 0) return -1;
  return Math.max(-1, Math.min(1, dot / denom));
}

/**
 * Maps cosine similarity to a 0..100 match percentage.
 * Cosine <= 0 maps to 0%; cosine 1.0 maps to 100%.
 */
export function similarityToPercentage(similarity) {
  const clamped = Math.max(0, Math.min(1, similarity));
  return Number((clamped * 100).toFixed(2));
}

/**
 * Computes the L2-normalized centroid (prototype) embedding across a student's
 * enrolled expression and pose vectors.
 */
export function computeCentroidVector(enrolledVectors) {
  if (!Array.isArray(enrolledVectors) || enrolledVectors.length === 0) {
    return null;
  }
  const dim = enrolledVectors[0].length;
  const sum = new Array(dim).fill(0);
  let count = 0;

  for (const vec of enrolledVectors) {
    if (!Array.isArray(vec) || vec.length !== dim) continue;
    for (let i = 0; i < dim; i++) {
      sum[i] += vec[i];
    }
    count++;
  }
  if (count === 0) return null;

  let normSq = 0;
  for (let i = 0; i < dim; i++) {
    sum[i] /= count;
    normSq += sum[i] * sum[i];
  }
  const norm = Math.sqrt(normSq);
  if (norm === 0) return null;
  return sum.map((v) => v / norm);
}

/**
 * Evaluates a single probe vector against a student's enrolled expression/pose bank
 * and trained centroid prototype.
 */
export function scoreProbeAgainstStudent(probeVector, enrolledVectors) {
  let bestPoseSim = -1;
  for (const storedVec of enrolledVectors) {
    if (storedVec.length !== probeVector.length) continue;
    const sim = cosineSimilarity(probeVector, storedVec);
    if (sim > bestPoseSim) {
      bestPoseSim = sim;
    }
  }

  const centroid = computeCentroidVector(enrolledVectors);
  const centroidSim = centroid ? cosineSimilarity(probeVector, centroid) : bestPoseSim;
  const blended = 0.6 * bestPoseSim + 0.4 * centroidSim;
  const effectiveSim = Math.max(bestPoseSim, blended);

  return {
    similarity: Number(effectiveSim.toFixed(6)),
    match_percentage: similarityToPercentage(effectiveSim),
  };
}

/**
 * Matches one or more classroom probe vectors against enrolled students.
 * Prevents the same student from being matched twice in a single frame/batch
 * by assigning highest-confidence pairs greedily.
 */
export function matchClassroomProbes(probeVectors, enrolledStudentsWithVectors, threshold = 75) {
  const normalizedProbes = probeVectors.map((vec, idx) =>
    normalizeVector(vec, `probe_vectors[${idx}]`)
  );

  const candidatePairs = [];
  for (let pIdx = 0; pIdx < normalizedProbes.length; pIdx++) {
    const probe = normalizedProbes[pIdx];
    for (const student of enrolledStudentsWithVectors) {
      const { similarity, match_percentage } = scoreProbeAgainstStudent(
        probe,
        student.faceVectors
      );
      if (match_percentage >= threshold) {
        candidatePairs.push({
          probe_index: pIdx,
          student_id: student.student_id,
          usn: student.usn,
          name: student.name,
          similarity,
          match_percentage,
        });
      }
    }
  }

  // Greedy highest-confidence assignment (1 probe <-> at most 1 student)
  candidatePairs.sort((a, b) => b.match_percentage - a.match_percentage);
  const assignedProbes = new Set();
  const assignedStudents = new Set();
  const matchedResults = [];
  const duplicateDetections = [];

  for (const pair of candidatePairs) {
    if (assignedProbes.has(pair.probe_index)) {
      continue;
    }
    if (assignedStudents.has(pair.student_id)) {
      // Same student appeared in another uploaded classroom photo
      assignedProbes.add(pair.probe_index);
      duplicateDetections.push({
        probe_index: pair.probe_index,
        student_id: pair.student_id,
        usn: pair.usn,
        match_percentage: pair.match_percentage,
      });
      continue;
    }
    assignedProbes.add(pair.probe_index);
    assignedStudents.add(pair.student_id);
    matchedResults.push({
      ...pair,
      matched: true,
    });
  }

  const unmatchedProbes = [];
  for (let pIdx = 0; pIdx < normalizedProbes.length; pIdx++) {
    if (!assignedProbes.has(pIdx)) {
      // Find best below-threshold score for diagnostic visibility
      let bestCandidate = null;
      for (const student of enrolledStudentsWithVectors) {
        const score = scoreProbeAgainstStudent(
          normalizedProbes[pIdx],
          student.faceVectors
        );
        if (!bestCandidate || score.match_percentage > bestCandidate.match_percentage) {
          bestCandidate = {
            probe_index: pIdx,
            matched: false,
            best_match_percentage: score.match_percentage,
          };
        }
      }
      unmatchedProbes.push(
        bestCandidate || { probe_index: pIdx, matched: false, best_match_percentage: 0 }
      );
    }
  }

  return {
    threshold,
    matched: matchedResults,
    duplicate_detections: duplicateDetections,
    unmatched_probes: unmatchedProbes,
  };
}
